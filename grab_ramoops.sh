#!/usr/bin/env bash
# Capture kernel ramoops console buffer from DRAM (survives warm reboots).
# Chain: fresh window -> plstage (stage2 payload) -> memread 0x54410000 0xE0000
cd /home/altair/Projects/cwowdefu-p12w || exit 1
MTK=/nix/store/15rf4ljxz2jrhxg30hn00dmka83il4sc-mtkclient-2.1.4.1/bin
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
log "=== ramoops watcher started ==="
while true; do
  if present; then
    n=0; while present && [ "$n" -lt 360 ]; do sleep 5; n=$((n+1)); done
    present || log "unplug detected"
  fi
  n=0
  while ! present && [ "$n" -lt 360 ]; do sleep 2; n=$((n+1)); done
  present || continue
  log "FRESH window: plstage + ramoops memread"
  timeout 60 nix shell nixpkgs#mtkclient --command sh -c "cd /home/altair/Projects/cwowdefu-p12w && mtk plstage" >> logs/ramoops_run.log 2>&1
  log "plstage rc=$?"
  sleep 1
  : > logs/stage2_ramoops.log
  timeout 120 "$MTK/stage2" memread 0x54410000 917504 --filename work/ramoops.bin >> logs/stage2_ramoops.log 2>&1
  log "memread rc=$?"
  [ -s work/ramoops.bin ] && { log "RAMOOPS CAPTURED $(stat -c %s work/ramoops.bin) bytes"; exit 0; }
done
