#!/usr/bin/env bash
# One-window bulk backup: reads all small/critical partitions in a single DA session.
# LISTEN-FIRST: start this, then do the unplug->power->replug cycle.
cd /home/altair/Projects/cwowdefu-p12w || exit 1
mkdir -p backup
PARTS="gpt,vbmeta_a,vbmeta_b,vbmeta_system_a,vbmeta_system_b,vbmeta_vendor_a,vbmeta_vendor_b,boot_a,boot_b,vendor_boot_a,vendor_boot_b,dtbo_a,dtbo_b,lk_a,lk_b,tee_a,tee_b,sspm_a,sspm_b,scp_a,scp_b,spmfw_a,spmfw_b,gz_a,gz_b,md1img_a,md1img_b,logo,para,proinfo,seccfg,sec1,frp,nvram,nvdata,nvcfg,protect1,protect2,persist,metadata,expdb,boot_para,otp,flashinfo"
FILES=""
IFS=',' read -ra P <<< "$PARTS"
for p in "${P[@]}"; do FILES="$FILES,backup/$p.bin"; done
FILES="${FILES#,}"
echo "[$(date +%H:%M:%S)] backup listener armed (${#P[@]} targets)" >> logs/auto_dump.log
timeout 1800 nix shell nixpkgs#mtkclient --command sh -c "cd /home/altair/Projects/cwowdefu-p12w && mtk r '$PARTS' '$FILES' --preloader firmware/preloader_gfh.bin" >> logs/backup_run.log 2>&1
rc=$?
echo "[$(date +%H:%M:%S)] backup rc=$rc" >> logs/auto_dump.log
ls -la backup/ >> logs/auto_dump.log 2>&1
