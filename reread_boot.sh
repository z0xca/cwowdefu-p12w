#!/usr/bin/env bash
# Re-read boot_a at FULL length (bulk backup capped at 8MB).
# LISTEN-FIRST: start this, then do the unplug->power->replug cycle.
cd /home/altair/Projects/cwowdefu-p12w || exit 1
echo "[$(date +%H:%M:%S)] boot_a-fullread listener armed" >> logs/auto_dump.log
timeout 900 nix shell nixpkgs#mtkclient --command sh -c "cd /home/altair/Projects/cwowdefu-p12w && mtk r boot_a backup/boot_a_full.bin --preloader firmware/preloader_gfh.bin" >> logs/boot_a_read.log 2>&1
echo "[$(date +%H:%M:%S)] boot_a rc=$?" >> logs/auto_dump.log
