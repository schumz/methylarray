process SESAME_POOBAH_QC {

    tag "sesame_poobah_qc"
    label 'process_high'
    conda "${moduleDir}/environment.yml"
    container "${ workflow.containerEngine == 'singularity' && !task.ext.singularity_pull_docker_container ?
        'https://community-cr-prod.seqera.io/docker/registry/v2/blobs/sha256/6d/6ddf437698ee9234b38ca185d417ee174958d9d95cb4bbaa1efa6dc54ab8df6a/data' :
        'community.wave.seqera.io/library/bioconductor-biocparallel_bioconductor-illuminahumanmethylationepicv2anno.20a1.hg38_bioconductor-illuminahumanmethylationepicv2manifest_bioconductor-minfi_pruned:6b51385c6742da55' }"

    input:
    path rg0_rds
    path targets_tsv
    path idat_dir

    output:
    path "beta_norm.rds"                           , emit: beta_norm_rds
    path "rg_filtered.rds"                         , emit: rg_filt_rds
    path "targets_filtered.tsv"                    , emit: targets_filt_tsv
    path "02_hist_failrate_per_sample_masking.png" , emit: failrate_plot
    path "masking_failrate_per_sample.csv"         , emit: failrate_per_sample_csv
    path "masking_failrate_per_probe.csv"          , emit: failrate_per_probe_csv
    path "dropped_samples.csv"                     , optional: true, emit: dropped_samples_csv
    path "versions.yml"                            , emit: versions

    when:
    task.ext.when == null || task.ext.when

    script:
    def args = task.ext.args ?: ''
    """
    sesame_poobah_qc.R \\
        --rg0         ${rg0_rds} \\
        --targets     ${targets_tsv} \\
        --out-beta    beta_norm.rds \\
        --out-rg      rg_filtered.rds \\
        --out-targets targets_filtered.tsv \\
        ${args}

    cat <<-END_VERSIONS > versions.yml
    "${task.process}":
        r-base: \$(R --version | head -n 1 | sed 's/R version //' | sed 's/ (.*//')
        r-sesame: \$(Rscript -e "cat(as.character(packageVersion('sesame')))")
        r-minfi: \$(Rscript -e "cat(as.character(packageVersion('minfi')))")
    END_VERSIONS
    """

    stub:
    """
    touch beta_norm.rds
    touch rg_filtered.rds
    touch targets_filtered.tsv
    touch 02_hist_failrate_per_sample_masking.png
    touch masking_failrate_per_sample.csv
    touch masking_failrate_per_probe.csv
    touch dropped_samples.csv

    cat <<-END_VERSIONS > versions.yml
    "${task.process}":
        r-base: 4.5.3
        r-sesame: 1.28.1
        r-minfi: 1.56.0
    END_VERSIONS
    """
}
