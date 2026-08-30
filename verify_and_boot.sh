#!/usr/bin/env bash
# One dance: read back boot_a + vendor_boot_a for verification, then let mtk exit
# (tablet reboots) and watch for adb.
cd /home/altair/Projects/cwowdefu-p12w || exit 1
LOG=logs/auto_dump.log
log() { echo "[$(date +%H:%M:%S)] $*" >> "$LOG"; }
present() {
  local d dir
  for d in /sys/bus/usb/devices/*/idProduct; do
    dir=$(dirname "$d")
    [ "$(cat $dir/idVendor 2>/dev/null)" = "0e8d" ] && [ "$(cat $dir/idProduct 2>/dev/null)" != "e616" ] && return 0
  done
  return 1
}
mkdir -p work/verify_nofbe
log "verify2: waiting for unplug..."
while present; do sleep 3; done
log "verify2: arming mtk r (one file per partition)"
timeout 1800 nix shell nixpkgs#mtkclient --command sh -c "mtk r boot_a,vendor_boot_a work/verify_nofbe/boot_a.bin,work/verify_nofbe/vendor_boot_a.bin --preloader firmware/preloader_gfh.bin" >> logs/nofbe_verify2.log 2>&1
log "verify2 rc=$?"
