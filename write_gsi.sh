#!/usr/bin/env bash
# Write Android 12 arm64-ab GSI into system_a extent INSIDE super partition.
# Absolute flash offset = super_start(0x3C000000) + system_a_extent(0x100000) = 0x3C100000
# Reversible: full old state in backup/super.bin + work/system_a.img.
cd /home/altair/Projects/cwowdefu-p12w || exit 1
echo "[$(date +%H:%M:%S)] GSI WRITE listener armed" >> logs/auto_dump.log
timeout 1800 nix shell nixpkgs#mtkclient --command sh -c "cd /home/altair/Projects/cwowdefu-p12w && mtk wo 0x3C100000 0x90B3A000 firmware/gsi_a12_arm64ab.img --preloader firmware/preloader_gfh.bin" >> logs/gsi_write.log 2>&1
echo "[$(date +%H:%M:%S)] gsi-write rc=$?" >> logs/auto_dump.log
