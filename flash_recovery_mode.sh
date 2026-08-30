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
log "keysperm: waiting for unplug..."
while present; do sleep 3; done
log "keysperm: arming mtk w boot_a,para"
timeout 1800 nix shell nixpkgs#mtkclient --command sh -c "mtk w boot_a,para work/bootmod/boot_keys_perm.img,work/para_recovery.bin --preloader firmware/preloader_gfh.bin --skipwdt" >> logs/keysperm_write.log 2>&1
log "keysperm rc=$?"
