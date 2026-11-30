#!/usr/bin/env bash
set -euo pipefail

CHUNK_UBAMS=()
SUBSET_DIR=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --expected-chunks) EXPECTED="$2"; shift 2 ;;
    --output-ubam) OUT_UBAM="$2"; shift 2 ;;
    --qc-list) QC_LIST="$2"; shift 2 ;;
    --subset-dir) SUBSET_DIR="$2"; shift 2 ;;
    --threads) THREADS="$2"; shift 2 ;;
    --chunk-ubams)
      shift
      while [[ $# -gt 0 && ! "$1" =~ ^-- ]]; do
        CHUNK_UBAMS+=("$1")
        shift
      done
      ;;
    *) echo "Unknown arg: $1" >&2; exit 1 ;;
  esac
done

module load samtools
mkdir -p "$(dirname "${OUT_UBAM}")"

# Verify integrity of all chunk uBAMs using samtools quickcheck -u
printf "%s\n" "${CHUNK_UBAMS[@]}" | \
  grep -v -f <(samtools quickcheck -u -v "${CHUNK_UBAMS[@]}" || true) > "${QC_LIST}" || true

VALID_COUNT=$(wc -l < "${QC_LIST}")
if [[ "${VALID_COUNT}" -ne "${EXPECTED}" ]]; then
  echo "ERROR: Expected ${EXPECTED} valid chunk uBAMs, found ${VALID_COUNT}. Keeping chunks for retry." >&2
  exit 1
fi

# Merge and index flowcell uBAM
samtools merge -f -@ "${THREADS}" -o "${OUT_UBAM}" -b "${QC_LIST}"
samtools index -@ "${THREADS}" "${OUT_UBAM}"

# Verify merged uBAM passes quickcheck before deleting chunk uBAMs (and temporary POD5 chunks)
samtools quickcheck -u "${OUT_UBAM}"
rm -f "${CHUNK_UBAMS[@]}"
rmdir "$(dirname "${CHUNK_UBAMS}")" 2>/dev/null || true

if [[ -n "${SUBSET_DIR}" && -d "${SUBSET_DIR}" ]]; then
  rm -rf "${SUBSET_DIR}"
fi

