process DMP_LIMMA {

    tag "dmp_limma"
    label 'process_medium'
    conda "${moduleDir}/environment.yml"
    container "${ workflow.containerEngine == 'singularity' && !task.ext.singularity_pull_docker_container ?
        'https://community-cr-prod.seqera.io/docker/registry/v2/blobs/sha256/2f/2f019a4a6abe10aa6a50f99e6eb21ed98dcbac6689610c0c5406cb39923520e9/data' :
        'community.wave.seqera.io/library/bioconductor-limma_bioconductor-sva_r-dplyr_r-optparse_pruned:7ba07feef955960f' }"

    input:
    path mvals_aligned_rds
    path bvals_aligned_rds
    path meta_aligned_csv

    output:
    path "DMP_limma__plate_in_model", optional: true, emit: dmp_plate_dir
    path "DMP_limma__combat"        , optional: true, emit: dmp_combat_dir
    path "DMP_limma__norm_only"     , emit: dmp_norm_dir
    path "versions.yml"             , emit: versions

    when:
    task.ext.when == null || task.ext.when

    script:
    def args = task.ext.args ?: ''
    """
    dmp_limma.R \\
        --mvals ${mvals_aligned_rds} \\
        --bvals ${bvals_aligned_rds} \\
        --meta  ${meta_aligned_csv} \\
        ${args}

    cat <<-END_VERSIONS > versions.yml
    "${task.process}":
        r-base: \$(R --version | head -n 1 | sed 's/R version //' | sed 's/ (.*//')
        r-limma: \$(Rscript -e "cat(as.character(packageVersion('limma')))")
    END_VERSIONS
    """

    stub:
    """
    mkdir DMP_limma__plate_in_model
    mkdir DMP_limma__combat
    mkdir DMP_limma__norm_only

    cat <<-END_VERSIONS > versions.yml
    "${task.process}":
        r-base: 4.5.3
        r-limma: 3.66.0
    END_VERSIONS
    """
}
