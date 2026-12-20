process IMPORT_IDAT {

    tag { sample_sheet.baseName }
    label 'process_medium'
    conda "${moduleDir}/environment.yml"
    container "${ workflow.containerEngine == 'singularity' && !task.ext.singularity_pull_docker_container ?
        'https://community-cr-prod.seqera.io/docker/registry/v2/blobs/sha256/8e/8e14c78289f1dd25f8e4308597f8d3f7f61a979d26d3a6ffc4434f4c3a8fd8a9/data' :
        'community.wave.seqera.io/library/bioconductor-illuminahumanmethylationepicv2anno.20a1.hg38_bioconductor-illuminahumanmethylationepicv2manifest_bioconductor-minfi_r-optparse_r-readr:2c5d473b1a3ef188' }"

    input:
    path sample_sheet
    path idat_dir

    output:
    path "rg0.rds"      , emit: rg_rds
    path "targets.tsv"  , emit: targets_tsv
    path "versions.yml" , emit: versions

    when:
    task.ext.when == null || task.ext.when

    script:
    def args = task.ext.args ?: ''
    """
    import_idat.R \\
        --sample-sheet ${sample_sheet} \\
        --idat-dir     ${idat_dir} \\
        ${args}

    cat <<-END_VERSIONS > versions.yml
    "${task.process}":
        r-base: \$(R --version | head -n 1 | sed 's/R version //' | sed 's/ (.*//')
        r-minfi: \$(Rscript -e "cat(as.character(packageVersion('minfi')))")
    END_VERSIONS
    """

    stub:
    """
    touch rg0.rds
    touch targets.tsv

    cat <<-END_VERSIONS > versions.yml
    "${task.process}":
        r-base: 4.5.3
        r-minfi: 1.56.0
    END_VERSIONS
    """
}
