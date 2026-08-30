#!/usr/bin/env bash
set -e
cd /home/altair/Projects/cwowdefu-p12w
SRC=work/vendor_a_nofbe.img
DST=work/vendor_a_adb.img
OLD='persist.sys.usb.config=none'
NEW='persist.sys.usb.config=adb'

echo "--- copying ---"
cp "$SRC" "$DST"
[ "$(wc -c < "$SRC")" = "$(wc -c < "$DST")" ] || { echo "SIZE MISMATCH AFTER COPY"; exit 1; }

for off in 17643281 609027174 609076027 619352936; do
  cur=$(dd if="$DST" bs=1 skip="$off" count=28 status=none | od -An -c | tr -s ' ' | tr -d '\n')
  echo "offset $off pre : $cur"
  # must be OLD followed by newline
  head=$(dd if="$DST" bs=1 skip="$off" count=27 status=none)
  nl=$(dd if="$DST" bs=1 skip=$((off+27)) count=1 status=none | od -An -c | tr -d ' \n')
  if [ "$head" != "$OLD" ] || [ "$nl" != '\n' ]; then
    echo "UNEXPECTED CONTENT at $off (head='$head' next='$nl') - ABORT"; exit 1
  fi
  printf '%s\n\n' "$NEW" | dd of="$DST" bs=1 seek="$off" conv=notrunc status=none
  post=$(dd if="$DST" bs=1 skip="$off" count=28 status=none | od -An -c | tr -s ' ' | tr -d '\n')
  echo "offset $off post: $post"
done

# ro.vendor.usb.kpoc_adb=0  (24 bytes) -> ro.debuggable=1 + padding comment (24 bytes)
koff=17639322
kold='ro.vendor.usb.kpoc_adb=0'
knew=$'ro.debuggable=1\n#kpocpad'
cur=$(dd if="$DST" bs=1 skip="$koff" count=24 status=none)
if [ "$cur" = "$kold" ]; then
  [ ${#knew} -eq 24 ] || { echo "PAD LENGTH WRONG: ${#knew}"; exit 1; }
  printf '%s' "$knew" | dd of="$DST" bs=1 seek="$koff" conv=notrunc status=none
  echo "kpoc line -> ro.debuggable=1 (24 bytes, in place)"
else
  echo "kpoc line not as expected ('$cur') - skipped, not fatal"
fi

echo "--- final size check ---"
echo "src=$(wc -c < "$SRC")  dst=$(wc -c < "$DST")"
[ "$(wc -c < "$SRC")" = "$(wc -c < "$DST")" ] || { echo "SIZE CHANGED - ABORT"; exit 1; }
