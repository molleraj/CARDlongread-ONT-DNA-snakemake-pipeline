#!/usr/bin/env bash
set -euo pipefail
ulimit -n 32768 -u 32768 || true

while [[ $# -gt 0 ]]; do
  case "$1" in
    --module) PB_MOD="$2"; shift 2 ;;
    --sample) SAMPLE_ID="$2"; shift 2 ;;
    --flowcell) FLOWCELL="$2"; shift 2 ;;
    --in-bam) IN_BAM="$2"; shift 2 ;;
    --ref) REF="$2"; shift 2 ;;
    --gvcf) USE_GVCF="$2"; shift 2 ;;
    --output-vcf) OUT_VCF="$2"; shift 2 ;;
    --threads) THREADS="$2"; shift 2 ;;
    *) echo "Unknown arg: $1" >&2; exit 1 ;;
  esac
done

module load "${PB_MOD}" samtools

OUT_DIR="$(dirname "${OUT_VCF}")"
SCRATCH_DIR="/lscratch/${SLURM_JOB_ID:-$$}/${SAMPLE_ID}_${FLOWCELL}_dv"
mkdir -p "${OUT_DIR}" "${SCRATCH_DIR}"

GVCF_FLAG=()
if [[ "${USE_GVCF}" == "true" ]]; then
  GVCF_FLAG+=(--gvcf)
fi

pbrun deepvariant \
  --mode ont \
  --ref "${REF}" \
  --in-bam "${IN_BAM}" \
  --out-variants "${OUT_VCF}" \
  "${GVCF_FLAG[@]}" \
  --tmp-dir "${SCRATCH_DIR}/" \
  --logfile "${OUT_DIR}/${SAMPLE_ID}_${FLOWCELL}_parabricks_dv.log"

tabix -f -p vcf "${OUT_VCF}"
chmod -R 775 "${OUT_DIR}"
rm -rf "${SCRATCH_DIR}"

