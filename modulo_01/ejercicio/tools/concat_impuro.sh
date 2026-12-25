#!/usr/bin/env bash
set -euo pipefail
out="$1"; shift
: > "$out"
printf '<!-- generado en %s -->\n' "$(date +%s)" >> "$out"
for f in "$@"; do cat "$f" >> "$out"; done
