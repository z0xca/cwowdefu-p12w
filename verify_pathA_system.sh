#!/usr/bin/env bash
# PATH A: verify system_a write by reading back the start slice and checking ext4 magic.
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
log "pathA-verify: waiting for unplug..."
while present; do sleep 3; done
mkdir -p work/verify_pathA
log "pathA-verify: arming mtk ro 0x3c100000 (system_a start slice 16MB)"
timeout 1800 nix shell nixpkgs#mtkclient --command sh -c "cd /home/altair/Projects/cwowdefu-p12w && mtk ro 0x3C100000 0x1000000 work/verify_pathA/system_a_start.bin --preloader firmware/preloader_gfh.bin --skipwdt" >> logs/pathA_verify.log 2>&1
log "pathA-verify rc=$?"
