#!/usr/bin/env bash
# Write to the device with mtkclient, listen-first. See scripts/mtk-read.sh for
# the handshake explanation and the unplug -> power -> replug cycle.
#
#   ./scripts/mtk-write.sh <partition> <file>            # by GPT name
#   ./scripts/mtk-write.sh <offset> <length> <file>      # by raw offset
#
# Examples (offsets from docs/02-device.md):
#   ./scripts/mtk-write.sh 0x3c100000 0x90b3a000 work/gsi.img      # system_a
#   ./scripts/mtk-write.sh 0x111400000 0x25A15000 work/vendor.img  # vendor_a
#   ./scripts/mtk-write.sh boot_a work/bootmod/boot_goodkeys.img
#
# WARNING: never write nvram, nvdata, nvcfg, proinfo, protect1, protect2,
# seccfg or otp. They hold per-unit calibration and cannot be regenerated.
set -u
cd "$(dirname "$0")/.." || exit 1
. scripts/lib-usb.sh

case $# in
  2) FILE="$2"; CMD="w $1 $2";       DESC="write $2 -> $1" ;;
  3) FILE="$3"; CMD="wo $1 $2 $3";   DESC="write $3 -> $1+$2" ;;
  *) sed -n '2,16p' "$0"; exit 2 ;;
esac
[ -f "$FILE" ] || { echo "no such file: $FILE"; exit 1; }

case "$FILE $*" in
  *nvram*|*nvdata*|*nvcfg*|*proinfo*|*protect*|*seccfg*|*otp*)
    echo "REFUSING: that target is on the never-write list. See docs/01-access.md."; exit 1 ;;
esac

mkdir -p logs
echo "about to: mtk $CMD"
arm_window "$DESC"
mtk_run "$CMD" logs/mtk-write.log 3600
grep -E 'Wrote|Error|error' logs/mtk-write.log | tail -5
echo
echo "NOTE: 'Wrote ... with sector count N' reports the PARTITION size, not the"
echo "payload size. It is not verification. Read it back to verify."
