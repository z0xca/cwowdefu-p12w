#!/usr/bin/env bash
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
log "expdb8: waiting for unplug..."
while present; do sleep 3; done
log "expdb8: arming mtk r expdb"
timeout 1800 nix shell nixpkgs#mtkclient --command sh -c "mtk r expdb work/expdb8.bin --preloader firmware/preloader_gfh.bin" >> logs/expdb_read8.log 2>&1
log "expdb8 rc=$?"
