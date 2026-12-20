process FILTER_XY_NONCG_BEADS {

    tag "filter_xy_noncg_beads"
    label 'process_high'
    conda "${moduleDir}/environment.yml"
    container "${ workflow.containerEngine == 'singularity' && !task.ext.singularity_pull_docker_container ?
        'https://community-cr-prod.seqera.io/docker/registry/v2/blobs/sha256/69/69c71fe70dcf029d0b99a8efa26b36e892f820d84c0affecb190996f3b186cdf/data' :
        'community.wave.seqera.io/library/bioconductor-illuminahumanmethylationepicv2anno.20a1.hg38_bioconductor-illuminahumanmethylationepicv2manifest_bioconductor-minfi_r-optparse:eabc5d7be34936a6' }"

    input:
    path rg_filtered_rds
    path beta_norm_rds

    output:
    path "beta3.rds"             , emit: beta3_rds
    path "filtering_summary.tsv" , emit: filtering_summary_tsv
    path "versions.yml"          , emit: versions

    when:
    task.ext.when == null || task.ext.when

    script:
    def args = task.ext.args ?: ''
    """
    filter_xy_noncg_beads.R \\
        --rg          ${rg_filtered_rds} \\
        --beta-norm   ${beta_norm_rds} \\
        --out-beta    beta3.rds \\
        --out-summary filtering_summary.tsv \\
        ${args}

    cat <<-END_VERSIONS > versions.yml
    "${task.process}":
        r-base: \$(R --version | head -n 1 | sed 's/R version //' | sed 's/ (.*//')
        r-minfi: \$(Rscript -e "cat(as.character(packageVersion('minfi')))")
    END_VERSIONS
    """

    stub:
    """
    touch beta3.rds
    touch filtering_summary.tsv

    cat <<-END_VERSIONS > versions.yml
    "${task.process}":
        r-base: 4.5.3
        r-minfi: 1.56.0
    END_VERSIONS
    """
}
