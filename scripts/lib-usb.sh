# Shared helpers for the mtk-* scripts. Sourced, not executed.
#
# lsusb is NOT installed on this machine — it prints nothing and exits 0, which
# reads as "no device" and has caused two misdiagnoses. Always use sysfs.

MTK_PRELOADER=${MTK_PRELOADER:-firmware/preloader_gfh.bin}

# True while the device is enumerated in preloader mode (0e8d:2000).
preloader_present() {
  local d dir
  for d in /sys/bus/usb/devices/*/idProduct; do
    dir=$(dirname "$d")
    [ "$(cat "$dir/idVendor" 2>/dev/null)" = "0e8d" ] &&
    [ "$(cat "$d" 2>/dev/null)" = "2000" ] && return 0
  done
  return 1
}

# Block until the device is unplugged, so mtk is armed before it re-enumerates.
arm_window() {
  if preloader_present; then
    echo "device is present — UNPLUG IT NOW (waiting)..."
    while preloader_present; do sleep 2; done
    echo "unplug detected."
  fi
  echo "ARMED: $1"
  echo ">>> now hold POWER and replug the cable."
}

# $1 = mtk arguments, $2 = logfile, $3 = timeout seconds
mtk_run() {
  timeout "$3" nix shell nixpkgs#mtkclient --command \
    sh -c "cd '$PWD' && mtk $1 --preloader $MTK_PRELOADER" 2>&1 | tee -a "$2"
  echo "rc=${PIPESTATUS[0]}"
}
