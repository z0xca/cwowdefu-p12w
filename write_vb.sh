#!/usr/bin/env bash
# FLASH rebuilt vendor_boot into vendor_boot_a.
# LISTEN-FIRST: start this, then do the unplug->power->replug cycle.
cd /home/altair/Projects/cwowdefu-p12w || exit 1
echo "[$(date +%H:%M:%S)] vendor_boot WRITE listener armed" >> logs/auto_dump.log
timeout 900 nix shell nixpkgs#mtkclient --command sh -c "cd /home/altair/Projects/cwowdefu-p12w && mtk w vendor_boot_a work/vendor_boot_rebuilt.img --preloader firmware/preloader_gfh.bin" >> logs/vb_write.log 2>&1
echo "[$(date +%H:%M:%S)] vb-write rc=$?" >> logs/auto_dump.log
