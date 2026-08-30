#!/usr/bin/env bash
# Waits for unplug, THEN restores para partition (clears stuck boot-recovery flag).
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
log "para-fix: waiting for unplug..."
while present; do sleep 3; done
log "para-fix: arming mtk w para"
timeout 600 nix shell nixpkgs#mtkclient --command sh -c "cd /home/altair/Projects/cwowdefu-p12w && mtk w para backup/para.bin --preloader firmware/preloader_gfh.bin" >> logs/para_write.log 2>&1
log "para-write rc=$?"
