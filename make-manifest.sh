#!/usr/bin/env bash
# Regenerate BINARY-MANIFEST.md — records every image/dump by path, size and mtime.
# md5 is computed only for small critical files (large images would take far too long).
cd "$(dirname "$0")" || exit 1
OUT=BINARY-MANIFEST.md
{
  echo "# Binary artifact manifest"
  echo
  echo "Disk images and raw partition dumps are **not** tracked in git (47+ GB). This file records"
  echo "what exists on disk, so the repository documents the full artifact set even though it"
  echo "cannot store it."
  echo
  echo "Regenerate with \`./make-manifest.sh\`. Generated: $(date -u +%Y-%m-%dT%H:%M:%SZ)"
  echo
  echo "## Critical small files (md5 recorded)"
  echo
  echo '| Path | Bytes | md5 |'
  echo '|---|---:|---|'
  for f in firmware/preloader_gfh.bin firmware/preloader_ram.bin backup/gpt.bin work/vlabel.bin \
           work/zzz-marker3.rc work/zzz-marker4.rc work/zzz-marker5.rc hwparam.json .state; do
    [ -f "$f" ] && printf '| `%s` | %s | %s |\n' "$f" "$(wc -c < "$f")" "$(md5sum "$f" | cut -d' ' -f1)"
  done
  echo
  echo "## All images and dumps (path, size, mtime)"
  echo
  echo '| Path | Bytes | Modified |'
  echo '|---|---:|---|'
  find . \( -name '*.img' -o -name '*.bin' -o -name '*.xz' -o -name '*.gz' \) -type f \
    -printf '| `%p` | %s | %TY-%Tm-%Td %TH:%TM |\n' 2>/dev/null | sort
  echo
  echo "## Totals"
  echo
  printf -- '- files: %s\n' "$(find . \( -name '*.img' -o -name '*.bin' -o -name '*.xz' -o -name '*.gz' \) -type f | wc -l)"
  printf -- '- bytes: %s\n' "$(find . \( -name '*.img' -o -name '*.bin' -o -name '*.xz' -o -name '*.gz' \) -type f -printf '%s\n' 2>/dev/null | awk '{s+=$1} END{printf "%.1f GB", s/1073741824}')"
} > "$OUT"
echo "wrote $OUT ($(wc -l < "$OUT") lines)"
