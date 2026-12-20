process COVARIATE_PCA {

    tag "covariate_pca"
    label 'process_medium'
    conda "${moduleDir}/environment.yml"
    container "${ workflow.containerEngine == 'singularity' && !task.ext.singularity_pull_docker_container ?
        'https://community-cr-prod.seqera.io/docker/registry/v2/blobs/sha256/51/51dc5399397ceaf10f246a3a748e7367cde0db79f7cb0fe531ff7a4717887a91/data' :
        'community.wave.seqera.io/library/bioconductor-champ_r-dplyr_r-matrixstats_r-optparse_r-readr:f421852c1b517aed' }"

    input:
    path bvals_aligned_rds
    path meta_aligned_csv

    output:
    path "covariates_PC_association_minuslog10p.csv", emit: pc_association_csv
    path "covariate_checks.txt"                     , emit: covariate_checks_txt
    path "ChAMP_SVD"                                , optional: true, emit: champ_svd_dir
    path "versions.yml"                             , emit: versions

    when:
    task.ext.when == null || task.ext.when

    script:
    def args = task.ext.args ?: ''
    """
    covariate_pca.R \\
        --bvals ${bvals_aligned_rds} \\
        --meta  ${meta_aligned_csv} \\
        ${args}

    cat <<-END_VERSIONS > versions.yml
    "${task.process}":
        r-base: \$(R --version | head -n 1 | sed 's/R version //' | sed 's/ (.*//')
        bioconductor-champ: \$(Rscript -e "cat(as.character(packageVersion('ChAMP')))")
        bioconductor-sva: \$(Rscript -e "cat(as.character(packageVersion('sva')))")
    END_VERSIONS
    """

    stub:
    """
    touch covariates_PC_association_minuslog10p.csv
    touch covariate_checks.txt
    mkdir ChAMP_SVD

    cat <<-END_VERSIONS > versions.yml
    "${task.process}":
        r-base: 4.2.3
        bioconductor-champ: 2.28.0
        bioconductor-sva: 3.46.0
    END_VERSIONS
    """
}
