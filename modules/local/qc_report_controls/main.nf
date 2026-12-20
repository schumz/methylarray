process QC_REPORT_CONTROLS {

    tag "qc_report_controls"
    label 'process_medium'
    conda "${moduleDir}/environment.yml"
    container "${ workflow.containerEngine == 'singularity' && !task.ext.singularity_pull_docker_container ?
        'https://community-cr-prod.seqera.io/docker/registry/v2/blobs/sha256/69/69c71fe70dcf029d0b99a8efa26b36e892f820d84c0affecb190996f3b186cdf/data' :
        'community.wave.seqera.io/library/bioconductor-illuminahumanmethylationepicv2anno.20a1.hg38_bioconductor-illuminahumanmethylationepicv2manifest_bioconductor-minfi_r-optparse:eabc5d7be34936a6' }"

    input:
    path rg_rds

    output:
    path "00_qcReport.pdf"            , optional: true, emit: qc_report_pdf
    path "00_controlStrip_*.png"      , optional: true, emit: control_strip_plots
    path "03_control_bisulfite_I.png" , optional: true, emit: bisulfite_i_plot
    path "04_control_bisulfite_II.png", optional: true, emit: bisulfite_ii_plot
    path "versions.yml"               , emit: versions

    when:
    task.ext.when == null || task.ext.when

    script:
    def args = task.ext.args ?: ''
    """
    qc_report_controls.R --rg ${rg_rds} ${args}

    cat <<-END_VERSIONS > versions.yml
    "${task.process}":
        r-base: \$(R --version | head -n 1 | sed 's/R version //' | sed 's/ (.*//')
        r-minfi: \$(Rscript -e "cat(as.character(packageVersion('minfi')))")
    END_VERSIONS
    """

    stub:
    """
    touch 00_qcReport.pdf
    touch "00_controlStrip_stub.png"
    touch 03_control_bisulfite_I.png
    touch 04_control_bisulfite_II.png

    cat <<-END_VERSIONS > versions.yml
    "${task.process}":
        r-base: 4.5.3
        r-minfi: 1.56.0
    END_VERSIONS
    """
}
