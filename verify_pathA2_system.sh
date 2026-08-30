#!/usr/bin/env bash
# Verify patch2 GSI landed on system_a: read back 16MB start slice, cmp vs source.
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
log "pathA2-verify: waiting for unplug..."
while present; do sleep 3; done
mkdir -p work/verify_pathA2
log "pathA2-verify: arming mtk ro 0x3c100000 (system_a start 16MB)"
timeout 1800 nix shell nixpkgs#mtkclient --command sh -c "cd /home/altair/Projects/cwowdefu-p12w && mtk ro 0x3C100000 0x1000000 work/verify_pathA2/system_a_start.bin --preloader firmware/preloader_gfh.bin --skipwdt" >> logs/pathA2_verify.log 2>&1
log "pathA2-verify rc=$?"
