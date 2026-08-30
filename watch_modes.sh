#!/usr/bin/env bash
# Catch fastbootd/recovery-adb/fastboot during a normal boot attempt.
cd /home/altair/Projects/cwowdefu-p12w || exit 1
> work/fastbootd_watch.log
for i in $(seq 1 80); do
  for d in /sys/bus/usb/devices/*/; do
    if [ -f "$d/idVendor" ]; then
      v=$(cat "$d/idVendor" 2>/dev/null)
      p=$(cat "$d/idProduct" 2>/dev/null)
      prod=$(cat "$d/product" 2>/dev/null)
      ts=$(date +%T)
      if [ "$v" = "18d1" ] && [ "$p" = "4ee0" ]; then echo "$ts FASTBOOTD $prod"; fi
      if [ "$v" = "18d1" ] && [ "$p" = "d001" ]; then echo "$ts RECOVERY-ADB $prod"; fi
      if [ "$v" = "0e8d" ] && [ "$p" = "201c" ]; then echo "$ts LK-FASTBOOT"; fi
      if [ "$v" = "0e8d" ] && [ "$p" = "4ee1" ]; then echo "$ts ANDROID-ADB"; fi
    fi
  done
  sleep 5
done
