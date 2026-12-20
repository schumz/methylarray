process DMR_DMRCATE {

    tag "dmr_dmrcate"
    label 'process_medium'
    conda "${moduleDir}/environment.yml"
    // No Singularity image: the Seqera SIF build times out on DMRcate's dependency tree,
    // so Singularity converts this Docker image on the fly (docker://).
    container 'community.wave.seqera.io/library/bioconductor-annotationhub_bioconductor-biocparallel_bioconductor-comethdmr_bioconductor-dmrcate_pruned:55903a77c4da265e'

    input:
    path beta_dmr_uncollapsed_rds
    path targets_tsv
    path meta_aligned_csv

    output:
    path "DMR_DMRcate_EPICv2__plate_in_model", optional: true, emit: dmr_plate_dir
    path "DMR_DMRcate_EPICv2__combat"        , optional: true, emit: dmr_combat_dir
    path "DMR_DMRcate_EPICv2__norm_only"     , emit: dmr_norm_dir
    path "versions.yml"                      , emit: versions

    when:
    task.ext.when == null || task.ext.when

    script:
    def args       = task.ext.args ?: ''
    """
    dmr_dmrcate.R \\
        --beta-uc    ${beta_dmr_uncollapsed_rds} \\
        --targets    ${targets_tsv} \\
        --meta       ${meta_aligned_csv} \\
        ${args}

    cat <<-END_VERSIONS > versions.yml
    "${task.process}":
        r-base: \$(R --version | head -n 1 | sed 's/R version //' | sed 's/ (.*//')
        r-dmrcate: \$(Rscript -e "cat(as.character(packageVersion('DMRcate')))")
    END_VERSIONS
    """

    stub:
    """
    mkdir DMR_DMRcate_EPICv2__plate_in_model
    mkdir DMR_DMRcate_EPICv2__combat
    mkdir DMR_DMRcate_EPICv2__norm_only

    cat <<-END_VERSIONS > versions.yml
    "${task.process}":
        r-base: 4.5.3
        r-dmrcate: 3.6.0
    END_VERSIONS
    """
}
