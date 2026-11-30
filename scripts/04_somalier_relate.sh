#!/usr/bin/env bash
set -euo pipefail

EXTRACTS=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    --mamba-init) MAMBA_INIT="$2"; shift 2 ;;
    --somalier-env) SOMALIER_ENV="$2"; shift 2 ;;
    --gt-dir) GT_DIR="$2"; shift 2 ;;
    --out-prefix) OUT_PREFIX="$2"; shift 2 ;;
    --extracts)
      shift
      while [[ $# -gt 0 && ! "$1" =~ ^-- ]]; do
        EXTRACTS+=("$1")
        shift
      done
      ;;
    *) echo "Unknown arg: $1" >&2; exit 1 ;;
  esac
done

source "${MAMBA_INIT}"
mamba activate "${SOMALIER_ENV}"
mkdir -p "$(dirname "${OUT_PREFIX}")"

somalier relate \
  -o "${OUT_PREFIX}" \
  "${EXTRACTS[@]}" \
  "${GT_DIR}"/*.somalier

