#!/usr/bin/env Rscript
# Shared utility functions sourced by all pipeline R scripts.

say <- function(...) message(paste(..., collapse = " "))

req <- function(pkg) {
    if (!requireNamespace(pkg, quietly = TRUE)) stop("Missing package: ", pkg)
    suppressPackageStartupMessages(library(pkg, character.only = TRUE))
}

# Collapse EPICv2 replicate probes (e.g. cg00000029_TC21, cg00000029_BC11) to
# their prefix by averaging, ignoring NAs. Same logic as
# sesame::betasCollapseToPfx(), reimplemented so modules that only need this
# step don't have to pull in sesame and its dependency tree.
collapse_to_prefix <- function(betas) {
    pfx <- vapply(strsplit(rownames(betas), "_"), function(x) x[1], character(1))
    out <- do.call(cbind, lapply(seq_len(ncol(betas)), function(i) {
        vapply(split(betas[, i], pfx), mean, numeric(1), na.rm = TRUE)
    }))
    colnames(out) <- colnames(betas)
    out
}

save_png <- function(path, expr, w = 1200, h = 900, res = 150) {
    png(path, w, h, res = res)
    on.exit(dev.off(), add = TRUE)
    force(expr)
}
