#!/usr/bin/env bash
set -euo pipefail
ulimit -n 32768 -u 32768 || true

while [[ $# -gt 0 ]]; do
  case "$1" in
    --pod5-dir) POD5_DIR="$2"; shift 2 ;;
    --num-chunks) NUM_CHUNKS="$2"; shift 2 ;;
    --threads) THREADS="$2"; shift 2 ;;
    --sentinel) SENTINEL="$2"; shift 2 ;;
    *) echo "Unknown arg: $1" >&2; exit 1 ;;
  esac
done

SUMMARY="${POD5_DIR}/read_id_channel_summary.tsv"
SUBSET_DIR="${POD5_DIR}/channel_subset"
mkdir -p "${SUBSET_DIR}"

# Extract read_id and channel mapping
pod5 view "${POD5_DIR}"/*.pod5 \
  --include "read_id, channel" \
  --output "${SUMMARY}" \
  --force-overwrite

# Assign channels across 00..(NUM_CHUNKS-1)
python3 - <<'EOF' "${SUMMARY}" "${NUM_CHUNKS}" "${SUBSET_DIR}/channel_mapping.tsv"
import sys, polars as pl
summary_path, n_chunks, out_map = sys.argv, int(sys.argv), sys.argv
df = pl.read_csv(summary_path, separator="\t")
df = df.with_columns(
    (pl.col("channel") % n_chunks).map_elements(
        lambda x: f"channel_subset_pod5_group_{x:02d}_dir", return_dtype=pl.Utf8
    ).alias("target")
)
df.select(["read_id", "target"]).write_csv(out_map, separator="\t")
EOF

# Subset POD5s into chunk directories
pod5 subset "${POD5_DIR}"/*.pod5 \
  --table "${SUBSET_DIR}/channel_mapping.tsv" \
  --columns target \
  --output "${SUBSET_DIR}" \
  --template "{target}/subset.pod5" \
  --threads "${THREADS}" \
  --force-overwrite

# Ensure all chunk dirs exist and verify subset POD5s are non-empty before clearing originals
for i in $(seq -f "%02g" 0 $((NUM_CHUNKS - 1))); do
  mkdir -p "${SUBSET_DIR}/channel_subset_pod5_group_${i}_dir"
done

SUBSET_COUNT=$(find "${SUBSET_DIR}" -name "*.pod5" -size +0c | wc -l)
if [[ "${SUBSET_COUNT}" -gt 0 ]]; then
  rm -f "${POD5_DIR}"/*.pod5
  touch "${SENTINEL}"
else
  echo "ERROR: No non-empty subset POD5s created; aborting without deleting original POD5s." >&2
  exit 1
fi

