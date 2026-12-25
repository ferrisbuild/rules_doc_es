#!/usr/bin/env bash
set -euo pipefail
out="$1"; shift
: > "$out"
for f in "$@"; do
  printf '\n<!-- %s -->\n' "$f" >> "$out"
  cat "$f" >> "$out"
done
