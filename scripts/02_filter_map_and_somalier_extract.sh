#!/usr/bin/env bash
set -euo pipefail
ulimit -n 32768 -u 32768 || true

while [[ $# -gt 0 ]]; do
  case "$1" in
    --sample) SAMPLE_ID="$2"; shift 2 ;;
    --flowcell) FLOWCELL="$2"; shift 2 ;;
    --input-ubam) IN_UBAM="$2"; shift 2 ;;
    --ref) REF="$2"; shift 2 ;;
    --sites) SITES="$2"; shift 2 ;;
    --qscore) QSCORE="$2"; shift 2 ;;
    --mm2-opts) MM2_OPTS="$2"; shift 2 ;;
    --mamba-init) MAMBA_INIT="$2"; shift 2 ;;
    --somalier-env) SOMALIER_ENV="$2"; shift 2 ;;
    --output-bam) OUT_BAM="$2"; shift 2 ;;
    --output-somalier) OUT_SOMALIER="$2"; shift 2 ;;
    --threads) THREADS="$2"; shift 2 ;;
    *) echo "Unknown arg: $1" >&2; exit 1 ;;
  esac
done

module load samtools nanopack minimap2

SCRATCH_DIR="/lscratch/${SLURM_JOB_ID:-$$}/${SAMPLE_ID}_${FLOWCELL}"
mkdir -p "${SCRATCH_DIR}/aligned_bam" "${SCRATCH_DIR}/somalier"
mkdir -p "$(dirname "${OUT_BAM}")" "$(dirname "${OUT_SOMALIER}")"

TMP_BAM="${SCRATCH_DIR}/aligned_bam/$(basename "${OUT_BAM}")"
RG_LINE="@RG\tID:${SAMPLE_ID}_${FLOWCELL}\tSM:${SAMPLE_ID}\tPL:ONT"

# Convert uBAM -> FASTQ (preserving MM/ML tags) -> chopper -> minimap2 (with @RG) -> sort
samtools fastq -T MM,ML -@ 16 "${IN_UBAM}" | \
  chopper -t 16 -q "${QSCORE}" | \
  minimap2 ${MM2_OPTS} -R "${RG_LINE}" -t "${THREADS}" "${REF}" - | \
  samtools sort -@ "${THREADS}" -m 1200M -T "${SCRATCH_DIR}/sort_tmp" --write-index \
    -o "${TMP_BAM}##idx##${TMP_BAM}.bai"

# Copy sorted BAM and index to cohort output folder
cp "${TMP_BAM}" "${OUT_BAM}"
cp "${TMP_BAM}.bai" "${OUT_BAM}.bai"

# Run somalier extract on local scratch BAM (override SM tag so flowcells stay distinct)
source "${MAMBA_INIT}"
mamba activate "${SOMALIER_ENV}"

export SOMALIER_SAMPLE_NAME="${SAMPLE_ID}_${FLOWCELL}"
somalier extract \
  -s "${SITES}" \
  -f "${REF}" \
  "${TMP_BAM}" \
  -d "${SCRATCH_DIR}/somalier"

mv "${SCRATCH_DIR}/somalier/${SAMPLE_ID}_${FLOWCELL}.somalier" "${OUT_SOMALIER}"
rm -rf "${SCRATCH_DIR}"

