#!/usr/bin/env bash
# Read from the device with mtkclient, listen-first.
#
# The device only accepts a handshake in the first ~2 s after it is powered on,
# so mtkclient must already be waiting. This script waits for the preloader to
# DISAPPEAR from USB, then arms mtk. You then do: unplug -> hold power -> replug.
#
#   ./scripts/mtk-read.sh <partition> <outfile>          # by GPT name (full length)
#   ./scripts/mtk-read.sh <offset> <length> <outfile>    # by raw offset
#   ./scripts/mtk-read.sh gpt                            # print the partition table
#
# Offsets are in docs/02-device.md. Full GPT text: logs/printgpt_preloader.log
set -u
cd "$(dirname "$0")/.." || exit 1
. scripts/lib-usb.sh

case $# in
  1) [ "$1" = gpt ] || { echo "usage: see header"; exit 2; }
     CMD="printgpt"; DESC="printgpt"; OUT=logs/printgpt_preloader.log ;;
  2) CMD="r $1 $2";            DESC="read $1 -> $2";        OUT=logs/mtk-read.log ;;
  3) CMD="ro $1 $2 $3";        DESC="read $1+$2 -> $3";     OUT=logs/mtk-read.log ;;
  *) sed -n '2,12p' "$0"; exit 2 ;;
esac

mkdir -p logs
arm_window "$DESC"
mtk_run "$CMD" "$OUT" 1800
