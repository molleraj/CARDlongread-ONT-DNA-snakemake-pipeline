import pandas as pd

configfile: "config.yaml"

COHORT = config["cohort"].rstrip("/")
NUM_CHUNKS = int(config["dorado"]["num_chunks"])
CHUNKS = [f"{i:02d}" for i in range(NUM_CHUNKS)]
QSCORE = config["filtering_mapping"]["chopper_qscore"]
DV_EXT = "g.vcf.gz" if config["deepvariant"].get("gvcf", True) else "vcf.gz"

# Headerless 2-column TSV: Col 1 = sample name, Col 2 = flow cell ID
samples_df = pd.read_csv(
    config["samplesheet"],
    sep="\t",
    header=None,
    names=["sample", "flowcell"],
    comment="#",
    dtype=str,
).dropna(how="all")

SAMPLE_FLOWCELLS = list(zip(samples_df["sample"], samples_df["flowcell"]))


rule all:
    input:
        # Per-sample/flowcell Parabricks DeepVariant SNV calls
        [
            f"{COHORT}/DEEPVARIANT_SNVS/{s}/{fc}/{s}_{fc}.deepvariant.{DV_EXT}"
            for s, fc in SAMPLE_FLOWCELLS
        ],
        # Per-sample/flowcell Somalier extracts
        [
            f"{COHORT}/SOMALIER_EXTRACT/{s}/{fc}/{s}_{fc}.somalier"
            for s, fc in SAMPLE_FLOWCELLS
        ],
        # Cohort-wide Somalier relate output
        f"{COHORT}/SOMALIER_RELATE/somalier.pairs.tsv",
        f"{COHORT}/SOMALIER_RELATE/somalier.samples.tsv",


# Step 1a: Subset raw POD5s by channel into N chunks and delete original POD5s upon success
rule pod5_subset_and_clear:
    input:
        pod5_dir=f"{COHORT}/POD5/{{sample}}/{{flowcell}}",
    output:
        sentinel=f"{COHORT}/POD5/{{sample}}/{{flowcell}}/.subset_complete",
        chunk_dirs=directory(
            expand(
                f"{COHORT}/POD5/{{sample}}/{{flowcell}}/channel_subset/channel_subset_pod5_group_{{chunk}}_dir",
                chunk=CHUNKS,
                allow_missing=True,
            )
        ),
    params:
        num_chunks=NUM_CHUNKS,
    conda:
        config["dorado"]["pod5_conda_env"]
    threads: 32
    resources:
        mem_mb=64000,
        runtime=480,
        slurm_partition="norm",
    shell:
        """
        bash scripts/01a_pod5_subset_and_clear.sh \
            --pod5-dir {input.pod5_dir} \
            --num-chunks {params.num_chunks} \
            --threads {threads} \
            --sentinel {output.sentinel}
        """


# Step 1b: Dorado basecall each POD5 channel chunk
rule basecall_chunk:
    input:
        sentinel=f"{COHORT}/POD5/{{sample}}/{{flowcell}}/.subset_complete",
        chunk_dir=f"{COHORT}/POD5/{{sample}}/{{flowcell}}/channel_subset/channel_subset_pod5_group_{{chunk}}_dir",
    output:
        chunk_ubam=f"{COHORT}/BASECALLED_ONT_UBAM/{{sample}}/{{flowcell}}/chunks/{{sample}}_{{flowcell}}_channel_subset_pod5_group_{{chunk}}.bam",
        chunk_summary=f"{COHORT}/BASECALLED_ONT_UBAM/{{sample}}/{{flowcell}}/chunks/{{sample}}_{{flowcell}}_channel_subset_pod5_group_{{chunk}}_summary.txt",
    params:
        dorado_mod=config["dorado"]["module"],
        model_dir=config["dorado"]["model_dir"],
        model=config["dorado"]["model"],
        mods=config["dorado"]["modifications"],
    threads: 30
    resources:
        mem_mb=20000,
        runtime=240,
        slurm_partition="gpu",
        slurm_extra="--gres=gpu:a100:1,lscratch:40",
    shell:
        """
        bash scripts/01b_basecall_chunk.sh \
            --module {params.dorado_mod} \
            --model-dir {params.model_dir} \
            --model {params.model} \
            --modifications "{params.mods}" \
            --chunk-dir {input.chunk_dir} \
            --output-bam {output.chunk_ubam} \
            --output-summary {output.chunk_summary}
        """


# Step 1c: Check chunk integrity with samtools quickcheck, merge uBAM, and clean chunk uBAMs
rule merge_and_clean_ubams:
    input:
        chunk_ubams=expand(
            f"{COHORT}/BASECALLED_ONT_UBAM/{{sample}}/{{flowcell}}/chunks/{{sample}}_{{flowcell}}_channel_subset_pod5_group_{{chunk}}.bam",
            chunk=CHUNKS,
            allow_missing=True,
        ),
    output:
        ubam=f"{COHORT}/BASECALLED_ONT_UBAM/{{sample}}/{{flowcell}}/{{sample}}_{{flowcell}}_merged.ubam",
        bai=f"{COHORT}/BASECALLED_ONT_UBAM/{{sample}}/{{flowcell}}/{{sample}}_{{flowcell}}_merged.ubam.bai",
        qc_list=f"{COHORT}/BASECALLED_ONT_UBAM/{{sample}}/{{flowcell}}/{{sample}}_{{flowcell}}_successful_chunks.txt",
    params:
        num_chunks=NUM_CHUNKS,
        subset_dir=f"{COHORT}/POD5/{{sample}}/{{flowcell}}/channel_subset",
    threads: 30
    resources:
        mem_mb=32000,
        runtime=180,
        slurm_partition="norm",
    shell:
        """
        bash scripts/01c_merge_and_clean_ubams.sh \
            --expected-chunks {params.num_chunks} \
            --output-ubam {output.ubam} \
            --qc-list {output.qc_list} \
            --subset-dir {params.subset_dir} \
            --threads {threads} \
            --chunk-ubams {input.chunk_ubams}
        """


# Step 2 + 4a: Filter (chopper), map (minimap2) in /lscratch, save BAM, and run somalier extract
rule filter_map_and_somalier_extract:
    input:
        ubam=f"{COHORT}/BASECALLED_ONT_UBAM/{{sample}}/{{flowcell}}/{{sample}}_{{flowcell}}_merged.ubam",
        ref=config["reference_fasta"],
        sites=config["somalier_sites"],
    output:
        bam=f"{COHORT}/FILTERED_MAPPED_BAM/{{sample}}/{{flowcell}}/{{sample}}_{{flowcell}}.sorted_minimap2_bq{QSCORE}_filtered.bam",
        bai=f"{COHORT}/FILTERED_MAPPED_BAM/{{sample}}/{{flowcell}}/{{sample}}_{{flowcell}}.sorted_minimap2_bq{QSCORE}_filtered.bam.bai",
        somalier=f"{COHORT}/SOMALIER_EXTRACT/{{sample}}/{{flowcell}}/{{sample}}_{{flowcell}}.somalier",
    params:
        sample="{sample}",
        flowcell="{flowcell}",
        qscore=QSCORE,
        mm2_opts=config["filtering_mapping"]["minimap2_opts"],
        mamba_init=config["somalier"]["mamba_init"],
        somalier_env=config["somalier"]["env_name"],
    threads: 56
    resources:
        mem_mb=150000,
        runtime=480,
        slurm_partition="norm",
        slurm_extra="--gres=lscratch:300",
    shell:
        """
        bash scripts/02_filter_map_and_somalier_extract.sh \
            --sample {params.sample} \
            --flowcell {params.flowcell} \
            --input-ubam {input.ubam} \
            --ref {input.ref} \
            --sites {input.sites} \
            --qscore {params.qscore} \
            --mm2-opts "{params.mm2_opts}" \
            --mamba-init {params.mamba_init} \
            --somalier-env {params.somalier_env} \
            --output-bam {output.bam} \
            --output-somalier {output.somalier} \
            --threads {threads}
        """


# Step 3: SNV calling with Parabricks DeepVariant per sample/flowcell
rule parabricks_deepvariant:
    input:
        bam=f"{COHORT}/FILTERED_MAPPED_BAM/{{sample}}/{{flowcell}}/{{sample}}_{{flowcell}}.sorted_minimap2_bq{QSCORE}_filtered.bam",
        bai=f"{COHORT}/FILTERED_MAPPED_BAM/{{sample}}/{{flowcell}}/{{sample}}_{{flowcell}}.sorted_minimap2_bq{QSCORE}_filtered.bam.bai",
        ref=config["reference_fasta"],
    output:
        vcf=f"{COHORT}/DEEPVARIANT_SNVS/{{sample}}/{{flowcell}}/{{sample}}_{{flowcell}}.deepvariant.{DV_EXT}",
        tbi=f"{COHORT}/DEEPVARIANT_SNVS/{{sample}}/{{flowcell}}/{{sample}}_{{flowcell}}.deepvariant.{DV_EXT}.tbi",
    params:
        sample="{sample}",
        flowcell="{flowcell}",
        pb_mod=config["deepvariant"]["module"],
        gvcf="true" if config["deepvariant"].get("gvcf", True) else "false",
    threads: 56
    resources:
        mem_mb=200000,
        runtime=120,
        slurm_partition=config["deepvariant"]["partition"],
        slurm_extra="--gres=gpu:h200:1,lscratch:300",
    shell:
        """
        bash scripts/03_parabricks_deepvariant.sh \
            --module {params.pb_mod} \
            --sample {params.sample} \
            --flowcell {params.flowcell} \
            --in-bam {input.bam} \
            --ref {input.ref} \
            --gvcf {params.gvcf} \
            --output-vcf {output.vcf} \
            --threads {threads}
        """


# Step 4b: Somalier relate across all sample/flowcell extracts + ground truth genotypes
rule somalier_relate:
    input:
        extracts=[
            f"{COHORT}/SOMALIER_EXTRACT/{s}/{fc}/{s}_{fc}.somalier"
            for s, fc in SAMPLE_FLOWCELLS
        ],
    output:
        pairs=f"{COHORT}/SOMALIER_RELATE/somalier.pairs.tsv",
        samples=f"{COHORT}/SOMALIER_RELATE/somalier.samples.tsv",
        html=f"{COHORT}/SOMALIER_RELATE/somalier.html",
    params:
        gt_dir=config["ground_truth_somalier_dir"],
        out_prefix=f"{COHORT}/SOMALIER_RELATE/somalier",
        mamba_init=config["somalier"]["mamba_init"],
        somalier_env=config["somalier"]["env_name"],
    threads: 4
    resources:
        mem_mb=16000,
        runtime=60,
        slurm_partition="norm",
    shell:
        """
        bash scripts/04_somalier_relate.sh \
            --mamba-init {params.mamba_init} \
            --somalier-env {params.somalier_env} \
            --gt-dir {params.gt_dir} \
            --out-prefix {params.out_prefix} \
            --extracts {input.extracts}
        """

