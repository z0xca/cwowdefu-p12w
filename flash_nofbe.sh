#!/usr/bin/env bash
# Waits for unplug, THEN flashes boot_adb2 + vendor_boot_nofbe in one DA session,
# waits for next fresh window, reads both back for verification.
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
log "nofbe-flash: waiting for unplug..."
while present; do sleep 3; done
log "nofbe-flash: arming mtk w boot_a,vendor_boot_a"
timeout 3600 nix shell nixpkgs#mtkclient --command sh -c "cd /home/altair/Projects/cwowdefu-p12w && mtk w boot_a,vendor_boot_a work/bootmod/boot_adb2.img,work/vendor_boot_nofbe.img --preloader firmware/preloader_gfh.bin" >> logs/nofbe_write.log 2>&1
log "nofbe-write rc=$?"
mkdir -p work/verify_nofbe
log "nofbe-verify: waiting for unplug (do the power dance again)..."
while present; do sleep 3; done
log "nofbe-verify: arming mtk r"
timeout 3600 nix shell nixpkgs#mtkclient --command sh -c "cd /home/altair/Projects/cwowdefu-p12w && mtk r boot_a,vendor_boot_a work/verify_nofbe/boot_a.bin,work/verify_nofbe/vendor_boot_a.bin --preloader firmware/preloader_gfh.bin" >> logs/nofbe_verify.log 2>&1
log "nofbe-verify rc=$?"
