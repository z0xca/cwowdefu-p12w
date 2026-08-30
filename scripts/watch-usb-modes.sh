#!/usr/bin/env bash
# Print which USB mode the device enumerates in during a boot attempt.
# Useful for telling "booted to fastboot", "stuck in KPOC charging" and
# "reached Android adb" apart without touching the screen.
cd "$(dirname "$0")/.." || exit 1
echo "watching for $((${1:-400}))s — ctrl-C to stop"
for _ in $(seq 1 $(( ${1:-400} / 5 ))); do
  for d in /sys/bus/usb/devices/*/; do
    [ -f "$d/idVendor" ] || continue
    id="$(cat "$d/idVendor" 2>/dev/null):$(cat "$d/idProduct" 2>/dev/null)"
    case "$id" in
      0e8d:0003) echo "$(date +%T) BROM" ;;
      0e8d:2000) echo "$(date +%T) PRELOADER" ;;
      0e8d:2001|0e8d:20ff) echo "$(date +%T) KPOC CHARGING (not Android)" ;;
      0e8d:201c) echo "$(date +%T) 201c — LK-FASTBOOT *or* booted Android adb ($(cat "$d/product" 2>/dev/null))" ;;
      18d1:4ee0) echo "$(date +%T) FASTBOOTD" ;;
      18d1:d001) echo "$(date +%T) RECOVERY-ADB" ;;
      18d1:4ee1|18d1:4ee7) echo "$(date +%T) ANDROID-ADB" ;;
    esac
  done
  sleep 5
done
