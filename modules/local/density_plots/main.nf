process DENSITY_PLOTS {

    tag "density_plots"
    label 'process_medium'
    conda "${moduleDir}/environment.yml"
    container "${ workflow.containerEngine == 'singularity' && !task.ext.singularity_pull_docker_container ?
        'https://community-cr-prod.seqera.io/docker/registry/v2/blobs/sha256/69/69c71fe70dcf029d0b99a8efa26b36e892f820d84c0affecb190996f3b186cdf/data' :
        'community.wave.seqera.io/library/bioconductor-illuminahumanmethylationepicv2anno.20a1.hg38_bioconductor-illuminahumanmethylationepicv2manifest_bioconductor-minfi_r-optparse:eabc5d7be34936a6' }"

    input:
    path rg_rds
    path beta_norm_rds

    output:
    path "06_density_beta_raw.png"   , emit: density_raw_plot
    path "07_density_beta_sesame.png", emit: density_sesame_plot
    path "versions.yml"              , emit: versions

    when:
    task.ext.when == null || task.ext.when

    script:
    def args = task.ext.args ?: ''
    """
    density_plots.R \\
        --rg        ${rg_rds} \\
        --beta-norm ${beta_norm_rds} \\
        ${args}

    cat <<-END_VERSIONS > versions.yml
    "${task.process}":
        r-base: \$(R --version | head -n 1 | sed 's/R version //' | sed 's/ (.*//')
        r-minfi: \$(Rscript -e "cat(as.character(packageVersion('minfi')))")
    END_VERSIONS
    """

    stub:
    """
    touch 06_density_beta_raw.png
    touch 07_density_beta_sesame.png

    cat <<-END_VERSIONS > versions.yml
    "${task.process}":
        r-base: 4.5.3
        r-minfi: 1.56.0
    END_VERSIONS
    """
}
