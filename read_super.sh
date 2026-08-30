#!/usr/bin/env bash
# Read FULL super partition (6GB) for lpdump analysis.
# LISTEN-FIRST: start this, then do the unplug->power->replug cycle.
cd /home/altair/Projects/cwowdefu-p12w || exit 1
echo "[$(date +%H:%M:%S)] super-read listener armed" >> logs/auto_dump.log
timeout 1800 nix shell nixpkgs#mtkclient --command sh -c "cd /home/altair/Projects/cwowdefu-p12w && mtk r super backup/super.bin --preloader firmware/preloader_gfh.bin" >> logs/super_read.log 2>&1
echo "[$(date +%H:%M:%S)] super-read rc=$?" >> logs/auto_dump.log
