#!/usr/bin/env bash
# PATH A (sepolicy patch): flash boot_forceboot.img to boot_a via mtkclient DA.
# diet_boot = force_normal_boot=1, no permissive.
# Listener pattern: wait for unplug, then arm mtk fresh.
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
log "pathA: waiting for unplug..."
while present; do sleep 3; done
log "pathA: arming mtk w boot_a (boot_forceboot.img)"
timeout 1800 nix shell nixpkgs#mtkclient --command sh -c "mtk w boot_a work/bootmod/boot_forceboot.img --preloader firmware/preloader_gfh.bin --skipwdt" >> logs/pathA_write.log 2>&1
log "pathA rc=$?"
