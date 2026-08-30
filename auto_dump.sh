#!/usr/bin/env bash
# Auto-dump preloader from SRAM via plstage + stage2 memread.
# FRESHNESS-AWARE: only fires after the device has been ABSENT from USB
# and then reappears (i.e., a genuine unplug->replug cycle by the user).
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

log "=== watcher v2 started (pid $$) ==="
rm -f firmware/preloader_ram.bin firmware/preloader_hdr.bin firmware/DUMP_OK

attempt=0
while [ "$attempt" -lt 20 ]; do
  # Phase 1: wait for ABSENCE (user unplugs). If already absent, fine.
  if present; then
    log "--- waiting for UNPLUG (device currently present) ---"
    n=0
    while present && [ "$n" -lt 360 ]; do sleep 5; n=$((n+1)); done  # up to 30 min
    present && { log "still plugged after 30min; restarting loop"; continue; }
    log "unplug detected"
  fi

  # Phase 2: wait for APPEARANCE = fresh window
  log "--- window $((attempt+1)): waiting for REPLUG ---"
  n=0
  while ! present && [ "$n" -lt 360 ]; do sleep 2; n=$((n+1)); done  # up to 12 min
  present || { log "no replug within 12 min"; continue; }
  log "FRESH preloader detected"
  attempt=$((attempt+1))
  sleep 1

  : > logs/plstage_auto.log
  timeout 90 nix shell nixpkgs#mtkclient --command sh -c 'cd /home/altair/Projects/cwowdefu-p12w && mtk plstage' >> logs/plstage_auto.log 2>&1
  rc=$?
  log "plstage rc=$rc"
  if ! grep -qE 'Successfully loaded stage2|Jumping.*ok' logs/plstage_auto.log; then
    log "plstage failed; waiting for next replug"
    # ensure we don't instantly re-fire on the same window:
    n=0; while present && [ "$n" -lt 60 ]; do sleep 5; n=$((n+1)); done
    continue
  fi

  sleep 2   # let payload re-enumerate

  timeout 60 nix shell nixpkgs#mtkclient --command sh -c 'cd /home/altair/Projects/cwowdefu-p12w && stage2 memread 0x200000 0x40 --filename firmware/preloader_hdr.bin' >> logs/stage2_auto.log 2>&1
  log "hdr rc=$?"
  magic=$(od -An -tx1 -N4 firmware/preloader_hdr.bin 2>/dev/null | tr -d ' \n')
  len=$(od -An -tu4 -j32 -N4 firmware/preloader_hdr.bin 2>/dev/null | tr -d ' ')
  log "hdr magic=$magic len_field=$len"
  case "$len" in ''|*[!0-9]*) len=0 ;; esac
  if [ "$len" -lt 8192 ] || [ "$len" -gt 524288 ]; then
    len=786432
    log "implausible length, using $len"
  fi

  log "dumping $len bytes from 0x200000"
  timeout 300 nix shell nixpkgs#mtkclient --command sh -c "cd /home/altair/Projects/cwowdefu-p12w && stage2 memread 0x200000 $len --filename firmware/preloader_ram.bin" >> logs/stage2_auto.log 2>&1
  rc=$?
  sz=$(stat -c%s firmware/preloader_ram.bin 2>/dev/null || echo 0)
  magic=$(od -An -tx1 -N4 firmware/preloader_ram.bin 2>/dev/null | tr -d ' \n')
  log "dump rc=$rc size=$sz magic=$magic"

  if [ "$magic" = "4d4d4d01" ] && [ "$sz" -ge 65536 ]; then
    log "SUCCESS: preloader dumped ($sz bytes)"
    touch firmware/DUMP_OK
    exit 0
  fi
  log "no valid dump; next replug"
done
log "=== watcher giving up ==="
exit 1
