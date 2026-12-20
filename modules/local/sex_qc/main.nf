process SEX_QC {

    tag "sex_qc"
    label 'process_medium'
    conda "${moduleDir}/environment.yml"
    container "${ workflow.containerEngine == 'singularity' && !task.ext.singularity_pull_docker_container ?
        'https://community-cr-prod.seqera.io/docker/registry/v2/blobs/sha256/f2/f2aa25aed160cc92f6bc92e746fb602e396e7d36f22b26d6c15c7a77862f5cb2/data' :
        'community.wave.seqera.io/library/bioconductor-illuminahumanmethylationepicv2anno.20a1.hg38_bioconductor-illuminahumanmethylationepicv2manifest_bioconductor-minfi_r-dplyr_pruned:4178e783bf36d158' }"

    input:
    path rg_rds
    path targets_tsv
    path meta_file

    output:
    path "qc_predicted_sex.csv"          , emit: qc_pred_sex_csv
    path "08_plotSex_predicted.png"      , optional: true, emit: sex_plot
    path "sex_discordant_samples.csv"    , optional: true, emit: sex_discordant_csv
    path "versions.yml"                  , emit: versions

    when:
    task.ext.when == null || task.ext.when

    script:
    def args = task.ext.args ?: ''
    """
    sex_qc.R \\
        --rg      ${rg_rds} \\
        --targets ${targets_tsv} \\
        --meta    '${meta_file}' \\
        ${args}

    cat <<-END_VERSIONS > versions.yml
    "${task.process}":
        r-base: \$(R --version | head -n 1 | sed 's/R version //' | sed 's/ (.*//')
        r-minfi: \$(Rscript -e "cat(as.character(packageVersion('minfi')))")
    END_VERSIONS
    """

    stub:
    """
    touch qc_predicted_sex.csv
    touch 08_plotSex_predicted.png
    touch sex_discordant_samples.csv

    cat <<-END_VERSIONS > versions.yml
    "${task.process}":
        r-base: 4.5.3
        r-minfi: 1.56.0
    END_VERSIONS
    """
}
