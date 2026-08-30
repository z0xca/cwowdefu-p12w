#!/usr/bin/env bash
# Flash the PATH A+GSI patch2 (kernel bootstrap search) GSI into system_a.
# Reuses proven session-2 method: mtk wo 0x3C100000 0x90B3A000 <gsi>
# Listen-first: waits for unplug, then arms mtk fresh.
cd /home/altair/Projects/cwowdefu-p12w || exit 1
LOG=logs/auto_dump.log
log() { echo "[$(date +%H:%M:%S)] $*" >> "$LOG"; }
present() {
  local d dir
  for d in /sys/bus/usb/devices/*/idProduct; do
    dir=$(dirname "$d")
    [ "$(cat "$dir/idVendor" 2>/dev/null)" = "0e8d" ] && [ "$(cat "$dir/idProduct" 2>/dev/null)" != "e616" ] && return 0
  done
  return 1
}
log "pathA2-flash: waiting for unplug..."
while present; do sleep 3; done
log "pathA2-flash: arming mtk wo 0x3C100000 (patch2 GSI -> system_a)"
timeout 3600 nix shell nixpkgs#mtkclient --command sh -c "cd /home/altair/Projects/cwowdefu-p12w && mtk wo 0x3C100000 0x90B3A000 work/gsi_a12_patched_kernbootstrap.img --preloader firmware/preloader_gfh.bin --skipwdt" >> logs/pathA2_write.log 2>&1
log "pathA2-flash rc=$?"
