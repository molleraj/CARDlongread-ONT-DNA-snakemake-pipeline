# NIH CARD TNU/ANG ONT Long Read DNA Processing Snakemake Pipeline
## Introduction
A quick snakemake pipeline to summarize and automate the long read DNA processing steps we perform before Napu. This snakemake will automate steps from basecalling to somalier site extraction and relate steps needed for sample swap checks, and thus include basecalling (channel subsetting, basecalling chunks of channel POD5s, merging basecalled chunks), filtering (chopper, Q>10 reads), mapping (minimap2 against hg38 or reference of interest), SNV calling (GPU-optimized Parabricks DeepVariant for speed), somalier site extraction, and somalier relate given a folder of somalier extracts from an orthogonal ground truth genotype file.

Scripts used in this pipeline are based on those provided in our previously developed [CARDlongread-bioinformatics-tutorial](https://github.com/molleraj/CARDlongread-bioinformatics-tutorial/). In the future, we may included downstream steps like joint SNV calling, phasing, and SV calling as described in the tutorial.

## Output directory structure
```├── config.yaml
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
