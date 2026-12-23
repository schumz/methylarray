#!/usr/bin/env Rscript

suppressPackageStartupMessages(library(optparse))

option_list <- list(
  make_option("--beta-uc",          type="character", default=NULL,                    dest="beta_uc",          help="Path to uncollapsed beta RDS file"),
  make_option("--targets",          type="character", default=NULL,                    help="Path to targets TSV"),
  make_option("--meta",             type="character", default=NULL,                    help="Path to metadata CSV"),
  make_option("--genome-build",     type="character", default="hg38",                 dest="genome_build",     help="Genome build for extractRanges"),
  make_option("--keep-groups",      type="character", default=NULL,                   dest="keep_groups",      help="Comma-separated groups to keep (default: keep all groups present in metadata)"),
  make_option("--posreps-strategy", type="character", default="mean",                 dest="posreps_strategy", help="EPICv2 positional replicate strategy"),
  make_option("--epicv2-remap",     type="character", default="true",                 dest="epicv2_remap",     help="EPICv2 remap (true/false)"),
  make_option("--cofactors",        type="character", default="sex,age,bmi",          dest="cofactors",        help="Comma-separated cofactor names (must exist as columns in meta_aligned.csv)")
)
opt <- parse_args(OptionParser(option_list=option_list))

beta_path        <- opt$beta_uc
targets_path     <- opt$targets
meta_path        <- opt$meta
genome_build     <- opt$genome_build
keep_groups      <- if (!is.null(opt$keep_groups) && nzchar(opt$keep_groups)) trimws(strsplit(opt$keep_groups, ",")[[1]]) else NULL
posreps_strategy <- opt$posreps_strategy
epicv2_remap     <- tolower(opt$epicv2_remap)  %in% c("true","1","yes")

# Standard cofactor name → canonical column name in meta_aligned.csv
COF_MAP       <- c(sex="Sex", age="Age", bmi="BMI")
cofactors_raw <- trimws(tolower(strsplit(opt$cofactors, ",")[[1]]))
cofactors_raw <- cofactors_raw[nzchar(cofactors_raw)]
cof_cols      <- unname(ifelse(cofactors_raw %in% names(COF_MAP),
                               COF_MAP[cofactors_raw],
                               cofactors_raw))

if (is.null(beta_path)    || !file.exists(beta_path))    stop("Beta UC RDS not found: ", beta_path)
if (is.null(targets_path) || !file.exists(targets_path)) stop("Targets TSV not found: ", targets_path)
if (is.null(meta_path)    || !file.exists(meta_path))    stop("Metadata CSV not found: ", meta_path)

suppressPackageStartupMessages(library(readr))
suppressPackageStartupMessages(library(dplyr))
suppressPackageStartupMessages(library(limma))
suppressPackageStartupMessages(library(minfi))
suppressPackageStartupMessages(library(DMRcate))

# Génère toutes les paires de contrastes depuis un vecteur de groupes.
# Retourne une liste avec :
#   $matrix             — matrice de contrastes pour limma::contrasts.fit() / cpg.annotate()
#   $contrast_to_groups — liste nommée : nom_contraste → c(g_num, g_denom)
make_all_pairwise_contrasts <- function(groups, design) {
  groups_safe  <- make.names(groups)
  idx_pairs    <- combn(seq_along(groups), 2, simplify = FALSE)
  contr_exprs  <- vapply(idx_pairs, function(idx)
    paste0("group", groups_safe[idx[2]], " - group", groups_safe[idx[1]]), character(1))
  contr_names  <- vapply(idx_pairs, function(idx)
    paste0(groups[idx[2]], "_vs_", groups[idx[1]]), character(1))
  mat          <- limma::makeContrasts(contrasts = contr_exprs, levels = design)
  colnames(mat) <- contr_names
  list(
    matrix             = mat,
    contrast_to_groups = setNames(
      lapply(idx_pairs, function(idx) c(groups[idx[2]], groups[idx[1]])),
      contr_names
    )
  )
}

strip_leading_X_if_numeric <- function(x) sub("^X(?=\\d+$)", "", x, perl=TRUE)

clean_M <- function(M){
  bad <- !is.finite(M) | is.na(M)
  if (!any(bad)) return(M)
  keep_row <- rowSums(!bad) > 0
  M <- M[keep_row, , drop=FALSE]
  bad <- !is.finite(M) | is.na(M)
  rm <- rowMeans(M, na.rm=TRUE)
  idx <- which(bad, arr.ind=TRUE)
  if (nrow(idx) > 0) M[idx] <- rm[idx[,1]]
  M
}

tryCatch({
  meta <- readr::read_csv(meta_path, show_col_types=FALSE)
  targets <- readr::read_tsv(targets_path, show_col_types=FALSE)
  beta_uc <- readRDS(beta_path)

  if (!"Sample_id" %in% names(targets)) targets$Sample_id <- targets$Sample_Name
  targets$Sample_id <- as.character(targets$Sample_id)
  id_map <- setNames(as.character(targets$Sample_id), targets$Sample_Name)

  beta_cols <- strip_leading_X_if_numeric(colnames(beta_uc))
  mapped_ids <- unname(id_map[beta_cols])

  ok <- !is.na(mapped_ids)
  if (!all(ok)) {
    warning("DMR: dropping unmapped columns: ", sum(!ok))
    beta_uc <- beta_uc[, ok, drop=FALSE]
    mapped_ids <- mapped_ids[ok]
  }
  colnames(beta_uc) <- as.character(mapped_ids)

  meta$sample_id <- as.character(meta$sample_id)
  meta$group     <- toupper(trimws(meta$group))
  available_groups <- sort(unique(meta$group))
  message("Groups available in metadata: ", paste(available_groups, collapse=", "))
  if (!is.null(keep_groups)) {
    keep_groups      <- toupper(trimws(keep_groups))
    missing_in_meta  <- setdiff(keep_groups, available_groups)
    if (length(missing_in_meta) > 0)
      warning("Groups in --keep-groups not found in metadata: ", paste(missing_in_meta, collapse=", "))
    meta <- meta %>% dplyr::filter(group %in% keep_groups)
    message("Groups kept: ", paste(keep_groups, collapse=", "),
            " | Dropped: ", paste(setdiff(available_groups, keep_groups), collapse=", "))
  } else {
    message("--keep-groups not set: keeping all ", length(available_groups), " groups")
    keep_groups <- available_groups
  }

  common <- intersect(colnames(beta_uc), meta$sample_id)
  if (length(common) < 6) stop("Too few common samples between beta_uc and meta (n=", length(common), ")")

  meta_dmr <- meta[meta$sample_id %in% common, , drop=FALSE]
  meta_dmr <- meta_dmr[match(common, meta_dmr$sample_id), , drop=FALSE]
  beta_uc  <- beta_uc[, common, drop=FALSE]
  if (!identical(colnames(beta_uc), meta_dmr$sample_id)) {
    stop("Column names of beta_uc do not match meta_dmr$sample_id after alignment.")
  }

  # Coerce each cofactor to the appropriate type; Age/BMI get a _raw suffix
  # to preserve the original lowercase columns in meta_dmr
  for (col in cof_cols) {
    if (!col %in% names(meta_dmr)) stop("[DMR] Cofactor column not found in meta_aligned: ", col)
    if (col == "Sex") {
      meta_dmr[[col]] <- factor(meta_dmr[[col]])
    } else if (col %in% c("Age", "BMI")) {
      raw_col          <- paste0(col, "_raw")
      meta_dmr[[raw_col]] <- suppressWarnings(as.numeric(meta_dmr[[col]]))
    } else {
      num_try <- suppressWarnings(as.numeric(meta_dmr[[col]]))
      if (sum(is.na(num_try) & !is.na(meta_dmr[[col]])) == 0) {
        meta_dmr[[col]] <- num_try
      } else {
        meta_dmr[[col]] <- factor(meta_dmr[[col]])
      }
    }
  }

  # Translate cof_cols → formula column names (Age→Age_raw, BMI→BMI_raw, rest as-is)
  cof_formula_cols <- ifelse(cof_cols %in% c("Age", "BMI"),
                             paste0(cof_cols, "_raw"),
                             cof_cols)

  cell_cols <- intersect(names(meta_dmr), c("CD8T","CD4T","NK","Bcell","Mono","Neu","Gran"))
  if (length(cell_cols) >= 2) {
    cell_cols_use <- if ("Neu" %in% cell_cols) setdiff(cell_cols, "Neu") else cell_cols[-length(cell_cols)]
  } else {
    cell_cols_use <- cell_cols
  }

  meta_dmr$group <- factor(meta_dmr$group, levels=keep_groups)
  meta_dmr$Plate <- factor(meta_dmr$Plate)

  bt <- 1e-6
  beta_clip <- pmin(pmax(beta_uc, bt), 1 - bt)
  M <- minfi::logit2(beta_clip)
  M <- clean_M(M)

  run_dmrcate <- function(method=c("plate_in_model","combat","norm_only")) {
    method <- match.arg(method)
    dmr_dir <- paste0("DMR_DMRcate_EPICv2__", method)
    dir.create(dmr_dir, showWarnings=FALSE, recursive=TRUE)

    tryCatch({
      M_use <- M

      if (method == "combat") {
        if (!requireNamespace("sva", quietly=TRUE)) stop("[DMR] Package 'sva' required for ComBat method.")
        if (nlevels(meta_dmr$Plate) < 2) stop("[DMR] ComBat needs >=2 Plate levels.")

        # ComBat needs a model with an intercept (see dmp_limma.R)
        rhs_combat <- c("group", cof_formula_cols)
        if (length(cell_cols_use) > 0) rhs_combat <- c(rhs_combat, cell_cols_use)

        mod_combat <- model.matrix(as.formula(paste("~", paste(rhs_combat, collapse=" + "))), data=meta_dmr)
        colnames(mod_combat) <- make.names(colnames(mod_combat))

        M_use <- sva::ComBat(dat=as.matrix(M_use), batch=meta_dmr$Plate, mod=mod_combat, par.prior=TRUE, prior.plots=FALSE)
        M_use <- clean_M(M_use)
      }

      rhs <- c("0 + group", cof_formula_cols)
      if (length(cell_cols_use) > 0) rhs <- c(rhs, cell_cols_use)
      if (method == "plate_in_model") rhs <- c(rhs, "Plate")

      fml <- as.formula(paste("~", paste(rhs, collapse=" + ")))
      design <- model.matrix(fml, data=meta_dmr)
      colnames(design) <- make.names(colnames(design))
      if (!limma::is.fullrank(design)) stop("[DMR] Design not full-rank for method=", method)

      # SVA only for combat method
      if (method == "combat") {
        if (!requireNamespace("sva", quietly=TRUE)) stop("[DMR] Package 'sva' required for SVA.")
        rhs_sva <- c("0 + group", cof_formula_cols)
        if (length(cell_cols_use) > 0) rhs_sva <- c(rhs_sva, cell_cols_use)

        mod  <- model.matrix(as.formula(paste("~", paste(rhs_sva, collapse=" + "))), data=meta_dmr)
        colnames(mod) <- make.names(colnames(mod))
        mod0 <- model.matrix(~ 1, data=meta_dmr)

        k_est <- suppressWarnings(sva::num.sv(dat=as.matrix(M_use), mod=mod, method="be"))
        if (!is.finite(k_est) || k_est < 0) k_est <- 0L

        k_max <- max(0L, ncol(M_use) - qr(mod)$rank - 1L)
        k_use <- min(as.integer(k_est), as.integer(k_max))

        design0 <- design
        if (k_use > 0) {
          svobj <- sva::sva(dat=as.matrix(M_use), mod=mod, mod0=mod0, n.sv=k_use)
          sv <- svobj$sv; colnames(sv) <- paste0("SV", seq_len(ncol(sv)))
          design <- cbind(design, sv)

          while (k_use > 0 && !limma::is.fullrank(design)) {
            k_use <- k_use - 1L
            if (k_use == 0) { design <- design0; break }
            svobj <- sva::sva(dat=as.matrix(M_use), mod=mod, mod0=mod0, n.sv=k_use)
            sv <- svobj$sv; colnames(sv) <- paste0("SV", seq_len(ncol(sv)))
            design <- cbind(design0, sv)
          }
        }
        if (!limma::is.fullrank(design)) stop("[DMR] Design not full-rank after SVs.")
        write.csv(data.frame(n_samples=ncol(M_use), mod_rank=qr(mod)$rank, k_est=k_est, k_max=k_max, k_used=k_use),
                  file.path(dmr_dir, "SVA_k_selection.csv"), row.names=FALSE)
      }

      pairwise <- make_all_pairwise_contrasts(levels(droplevels(meta_dmr$group)), design)
      cont_mat <- pairwise$matrix

      dmr_summary <- list()

      for (cn in colnames(cont_mat)) {
        out_csv <- file.path(dmr_dir, paste0("DMRcate_", cn, "_ranges.csv"))
        dmr_summary[[cn]] <- tryCatch({
          ann <- DMRcate::cpg.annotate(
            object=M_use, datatype="array", what="M",
            analysis.type="differential",
            design=design,
            contrasts=TRUE,
            cont.matrix=cont_mat,
            coef=cn,
            arraytype="EPICv2",
            epicv2Filter=posreps_strategy,
            epicv2Remap=isTRUE(epicv2_remap),
            fdr=0.05
          )

          is_sig <- S4Vectors::mcols(ann@ranges)$is.sig
          n_sig <- sum(is_sig, na.rm=TRUE)

          if (is.na(n_sig) || n_sig == 0) {
            write.csv(data.frame(), out_csv, row.names=FALSE)
            data.frame(contrast=cn, nDMR=0)
          } else {
            dmr <- DMRcate::dmrcate(ann, lambda=1000, C=2)
            gr <- try(DMRcate::extractRanges(dmr, genome=genome_build), silent=TRUE)
            if (inherits(gr,"try-error") || is.null(gr) || length(gr)==0) {
              write.csv(data.frame(), out_csv, row.names=FALSE)
              data.frame(contrast=cn, nDMR=0)
            } else {
              df_out <- as.data.frame(gr)
              write.csv(df_out, out_csv, row.names=FALSE)
              data.frame(contrast=cn, nDMR=nrow(df_out))
            }
          }
        }, error = function(e) {
          message("ERROR in contrast ", cn, " (method=", method, "): ", conditionMessage(e))
          write.csv(data.frame(), out_csv, row.names=FALSE)
          data.frame(contrast=cn, nDMR=0)
        })
      }

      dmr_summary_df <- do.call(rbind, dmr_summary)
      write.csv(dmr_summary_df, file.path(dmr_dir, "DMRcate_summary_nDMR_per_contrast.csv"), row.names=FALSE)
      readr::write_csv(meta_dmr, file.path(dmr_dir, "meta_used.csv"))
    }, error = function(e) {
      message("ERROR in run_dmrcate(method=", method, "): ", conditionMessage(e))
      write.csv(
        data.frame(contrast=character(), nDMR=integer()),
        file.path(dmr_dir, "DMRcate_summary_nDMR_per_contrast.csv"),
        row.names=FALSE
      )
    })
  }

  dir.create("DMR_DMRcate_EPICv2__plate_in_model", showWarnings=FALSE, recursive=TRUE)
  dir.create("DMR_DMRcate_EPICv2__combat", showWarnings=FALSE, recursive=TRUE)
  dir.create("DMR_DMRcate_EPICv2__norm_only", showWarnings=FALSE, recursive=TRUE)

  run_dmrcate("plate_in_model")
  run_dmrcate("combat")
  run_dmrcate("norm_only")
}, error = function(e) {
  message("ERROR: ", conditionMessage(e))
  quit(status = 1)
})
