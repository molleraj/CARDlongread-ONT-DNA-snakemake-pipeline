# NIH CARD TNU/ANG ONT Long Read DNA Processing Snakemake Pipeline
## Introduction
A quick snakemake pipeline to summarize and automate the long read DNA processing steps we perform before [Napu](https://github.com/nanoporegenomics/napu_wf). This snakemake will automate steps from basecalling to somalier site extraction and relate steps needed for sample swap checks, and thus include basecalling (channel subsetting, basecalling chunks of channel POD5s, merging basecalled chunks), filtering (chopper, Q>10 reads), mapping (minimap2 against hg38 or reference of interest), SNV calling (GPU-optimized Parabricks DeepVariant for speed), somalier site extraction, and somalier relate given a folder of somalier extracts from an orthogonal ground truth genotype file.

Scripts used in this pipeline are based on those provided in our previously developed [CARDlongread-bioinformatics-tutorial](https://github.com/molleraj/CARDlongread-bioinformatics-tutorial/). In the future, we may included downstream steps like joint SNV calling, phasing, and SV calling as described in the tutorial.
## Summary of steps
1. **POD5 Channel Subsetting & Basecalling (`Dorado`):** Subsets raw POD5s by channel into `N` chunks, clears original POD5s upon subset completion, basecalls chunks on A100 GPUs (or other GPUs specified), verifies chunk integrity via `samtools quickcheck`, merges chunk uBAMs into a flow cell uBAM, and cleans temporary chunk uBAMs.
2. **Quality Filtering, Alignment & Somalier Extract (`chopper` + `minimap2` + `somalier`):** Filters reads by Q-score, injects `@RG` read group tags needed for Parabricks DeepVariant, aligns filtered reads against GRCh38 in `/lscratch`, saves sorted mapped BAM/BAI index, and extracts somalier genotype sketches per `(sample, flowcell)`.
3. **SNV/gVCF Calling (`Parabricks DeepVariant`):** Calls SNVs per `(sample, flowcell)` with fully GPU-accelerated NVIDIA Parabricks version of DeepVariant on H200 GPUs prior to sample-swap resolution.
4. **Cohort Sample-Swap & Sex Check (`somalier relate`):** Compares all flow cell extracts against ground-truth genotype extracts.

## Pipeline directory structure
```
├── config/
│ └── samples.tsv
├── config.yaml
├── Snakefile
├── envs/
│   └── pod5_0.3.27_env.yaml
├── profiles/
│   └── biowulf/
│       └── config.yaml
└── scripts/
    ├── 01a_pod5_subset_and_clear.sh
    ├── 01b_basecall_chunk.sh
    ├── 01c_merge_and_clean_ubams.sh
    ├── 02_filter_map_and_somalier_extract.sh
    ├── 03_parabricks_deepvariant.sh
    └── 04_somalier_relate.sh
```
## Usage on Biowulf

1. Edit `config.yaml` with your cohort path, reference FASTA, ground-truth `somalier` directory, and basecalling parameters.
2. Populate `config/samples.tsv` as a headerless two-column TSV (`SAMPLE_ID<tab>FLOWCELL`).
3. Dry-run and launch via SLURM:
   ```bash
   module load snakemake
   snakemake -n
   snakemake --profile profiles/biowulf --use-conda
   ```
