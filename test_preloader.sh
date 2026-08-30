#!/usr/bin/env bash
# Test our SRAM-dumped preloader against the device:
# fresh replug window -> mtk printgpt --preloader firmware/preloader_gfh.bin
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
log "=== preloader-test watcher started ==="
while true; do
  if present; then
    n=0; while present && [ "$n" -lt 360 ]; do sleep 5; n=$((n+1)); done
    present || log "unplug detected"
  fi
  n=0
  while ! present && [ "$n" -lt 360 ]; do sleep 2; n=$((n+1)); done
  present || continue
  log "FRESH window: running printgpt with dumped preloader"
  : > logs/printgpt_preloader.log
  timeout 120 nix shell nixpkgs#mtkclient --command sh -c 'cd /home/altair/Projects/cwowdefu-p12w && mtk printgpt --preloader firmware/preloader_gfh.bin' >> logs/printgpt_preloader.log 2>&1
  rc=$?
  log "printgpt rc=$rc"
  if grep -qE 'GPT Table|vbmeta_a' logs/printgpt_preloader.log; then
    log "SUCCESS: GPT READ - FULL FLASH ACCESS"
    touch firmware/GPT_OK
    exit 0
  fi
  grep -viE 'hint|power off' logs/printgpt_preloader.log | tail -5 >> "$LOG"
  log "retry on next replug"
  n=0; while present && [ "$n" -lt 60 ]; do sleep 5; n=$((n+1)); done
done
