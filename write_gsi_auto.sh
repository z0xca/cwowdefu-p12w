#!/usr/bin/env bash
# Waits for unplug, THEN starts GSI write in listen-first mode.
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
log "GSI-write: waiting for unplug..."
while present; do sleep 3; done
log "GSI-write: unplug detected; arming mtk wo"
timeout 1800 nix shell nixpkgs#mtkclient --command sh -c "cd /home/altair/Projects/cwowdefu-p12w && mtk wo 0x3C100000 0x90B3A000 firmware/gsi_a12_arm64ab.img --preloader firmware/preloader_gfh.bin" >> logs/gsi_write.log 2>&1
log "gsi-write rc=$?"
