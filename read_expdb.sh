#!/usr/bin/env bash
# Read FRESH expdb + para (post-bootloop) for crash logs.
cd /home/altair/Projects/cwowdefu-p12w || exit 1
echo "[$(date +%H:%M:%S)] expdb-fresh listener armed" >> logs/auto_dump.log
timeout 600 nix shell nixpkgs#mtkclient --command sh -c "cd /home/altair/Projects/cwowdefu-p12w && mtk r expdb backup/expdb_fresh.bin --preloader firmware/preloader_gfh.bin && mtk r para backup/para_fresh.bin --preloader firmware/preloader_gfh.bin" >> logs/expdb_read.log 2>&1
echo "[$(date +%H:%M:%S)] expdb rc=$?" >> logs/auto_dump.log
