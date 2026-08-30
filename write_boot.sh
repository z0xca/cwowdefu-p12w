#!/usr/bin/env bash
# Waits for unplug, THEN arms boot write of adb-enabled boot image.
cd /home/altair/Projects/cwowdefu-p12w || exit 1
LOG=logs/auto_dump.log
log() { echo "[$(date +%H:%M:%S)] $*" >> "$LOG"; }
present() {
  local d dir
  for d in /sys/bus/usb/devices/*/idProduct; do
    dir=$(dirname "$d")
    [ "$(cat "$dir/idVendor" 2>/dev/null)" = "0e8d" ] && [ "$(cat "$d" 2>/dev/null)" = "2000" ] && return 0
  done
  return 1
}
log "boot-write: waiting for unplug..."
while present; do sleep 3; done
log "boot-write: arming mtk w boot"
timeout 600 nix shell nixpkgs#mtkclient --command sh -c "cd /home/altair/Projects/cwowdefu-p12w && mtk w boot work/bootmod/boot_adb.img --preloader firmware/preloader_gfh.bin" >> logs/boot_write.log 2>&1
log "boot-write rc=$?"
