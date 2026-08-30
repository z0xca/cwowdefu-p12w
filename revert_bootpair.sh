#!/usr/bin/env bash
# Revert boot_a + vendor_boot_a to the pair that was live when the device
# last reached USB gadget config (0e8d:20ff "Phh-Treble Go").
cd /home/altair/Projects/cwowdefu-p12w || exit 1
LOG=logs/auto_dump.log
log() { echo "[$(date +%H:%M:%S)] $*" >> "$LOG"; }
present() {
  local d dir
  for d in /sys/bus/usb/devices/*/idProduct; do
    dir=$(dirname "$d")
    [ "$(cat "$dir/idVendor" 2>/dev/null)" = "0e8d" ] && [ "$(cat "$d" 2>/dev/null)" != "e616" ] && return 0
  done
  return 1
}
log "revertpair: waiting for unplug..."
while present; do sleep 3; done
log "revertpair: arming mtk w boot_a,vendor_boot_a (known-good pair)"
timeout 1800 nix shell nixpkgs#mtkclient --command sh -c "mtk w boot_a,vendor_boot_a work/bootmod/boot_adb.img,work/vendor_boot_rebuilt.img --preloader firmware/preloader_gfh.bin" >> logs/revert_pair.log 2>&1
log "revertpair rc=$?"
