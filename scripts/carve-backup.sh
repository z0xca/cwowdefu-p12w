#!/usr/bin/env bash
# Carve individual partitions out of the single contiguous flash backup.
# Usage: ./carve-backup.sh [blob] [outdir]
set -u
BLOB="${1:-backup_full/flash_0_to_userdata.bin}"
OUT="${2:-backup_full/parts}"
GPT="logs/printgpt_preloader.log"
[ -f "$BLOB" ] || { echo "missing blob: $BLOB"; exit 1; }
mkdir -p "$OUT"
BLOBSZ=$(wc -c < "$BLOB")
echo "blob: $BLOB ($BLOBSZ bytes)"
printf '%-22s %14s %12s  %s\n' NAME OFFSET LENGTH STATUS
grep -oE '^[A-Za-z0-9_]+: +Offset 0x[0-9a-f]+, Length 0x[0-9a-f]+' "$GPT" | while read -r line; do
  name=${line%%:*}
  off=$(echo "$line" | grep -oE 'Offset 0x[0-9a-f]+' | cut -d' ' -f2)
  len=$(echo "$line" | grep -oE 'Length 0x[0-9a-f]+' | cut -d' ' -f2)
  o=$((off)); l=$((len))
  if [ $((o + l)) -le "$BLOBSZ" ]; then
    dd if="$BLOB" of="$OUT/$name.bin" bs=1M iflag=skip_bytes,count_bytes \
       skip="$o" count="$l" status=none 2>/dev/null
    got=$(wc -c < "$OUT/$name.bin")
    [ "$got" -eq "$l" ] && st="OK" || st="SHORT($got)"
  else
    st="outside blob (skipped)"
  fi
  printf '%-22s %14s %12s  %s\n' "$name" "$off" "$len" "$st"
done
echo
echo "carved into $OUT/"
