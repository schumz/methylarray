process CELL_COMP {

    tag "cell_comp"
    label 'process_high'
    conda "${moduleDir}/environment.yml"
    container "${ workflow.containerEngine == 'singularity' && !task.ext.singularity_pull_docker_container ?
        'https://community-cr-prod.seqera.io/docker/registry/v2/blobs/sha256/a2/a293fe826012586628729be296dfd56c0183701d8bb3bc6f1b2e19d1a42a992b/data' :
        'community.wave.seqera.io/library/bioconductor-annotationhub_bioconductor-experimenthub_bioconductor-flowsorted.blood.epic_bioconductor-illuminahumanmethylationepicv2anno.20a1.hg38_pruned:058121a7f36253ea' }"

    input:
    path rg_rds

    output:
    path "cell_counts_blood.csv", emit: cell_counts_csv
    path "versions.yml"         , emit: versions

    when:
    task.ext.when == null || task.ext.when

    script:
    def args = task.ext.args ?: ''
    """
    cell_comp.R \\
        --rg  ${rg_rds} \\
        --out cell_counts_blood.csv \\
        ${args}

    cat <<-END_VERSIONS > versions.yml
    "${task.process}":
        r-base: \$(R --version | head -n 1 | sed 's/R version //' | sed 's/ (.*//')
        r-minfi: \$(Rscript -e "cat(as.character(packageVersion('minfi')))")
        bioconductor-flowsorted.blood.epic: \$(Rscript -e "cat(as.character(packageVersion('FlowSorted.Blood.EPIC')))")
    END_VERSIONS
    """

    stub:
    """
    touch cell_counts_blood.csv

    cat <<-END_VERSIONS > versions.yml
    "${task.process}":
        r-base: 4.5.3
        r-minfi: 1.56.0
        bioconductor-flowsorted.blood.epic: 2.14.0
    END_VERSIONS
    """
}
