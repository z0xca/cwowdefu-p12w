#!/usr/bin/env bash
# PATH A: write the PATCHED GSI into system_a (logical partition at abs UFS offset).
# Mirrors session 2 proven method: mtk wo 0x3C100000 0x90B3A000 <gsi>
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
log "pathA-sys: waiting for unplug..."
while present; do sleep 3; done
log "pathA-sys: arming mtk wo 0x3C100000 (patched GSI -> system_a)"
timeout 3600 nix shell nixpkgs#mtkclient --command sh -c "cd /home/altair/Projects/cwowdefu-p12w && mtk wo 0x3C100000 0x90B3A000 firmware/gsi_a12_arm64ab.img --preloader firmware/preloader_gfh.bin --skipwdt" >> logs/pathA_sys_write.log 2>&1
log "pathA-sys rc=$?"
