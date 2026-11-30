#!/usr/bin/env bash
set -euo pipefail

while [[ $# -gt 0 ]]; do
  case "$1" in
    --module) DORADO_MOD="$2"; shift 2 ;;
    --model-dir) MODEL_DIR="$2"; shift 2 ;;
    --model) MODEL="$2"; shift 2 ;;
    --modifications) MODS="$2"; shift 2 ;;
    --chunk-dir) CHUNK_DIR="$2"; shift 2 ;;
    --output-bam) OUT_BAM="$2"; shift 2 ;;
    --output-summary) OUT_SUMMARY="$2"; shift 2 ;;
    *) echo "Unknown arg: $1" >&2; exit 1 ;;
  esac
done

module load "${DORADO_MOD}"
mkdir -p "$(dirname "${OUT_BAM}")"

dorado basecaller -x cuda:all \
  "${MODEL_DIR}/${MODEL}" \
  "${CHUNK_DIR}" \
  --skip-model-compatibility-check \
  --modified-bases "${MODS}" > "${OUT_BAM}"

dorado summary "${OUT_BAM}" > "${OUT_SUMMARY}"

