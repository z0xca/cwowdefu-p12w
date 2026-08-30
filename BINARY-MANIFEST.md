# Binary artifact manifest

Disk images and raw partition dumps are **not** tracked in git (47+ GB). This file records
what exists on disk, so the repository documents the full artifact set even though it
cannot store it.

Regenerate with `./make-manifest.sh`. Generated: 2026-08-30T01:13:52Z

## Critical small files (md5 recorded)

| Path | Bytes | md5 |
|---|---:|---|
| `firmware/preloader_gfh.bin` | 284724 | a1eabebd8cfce9872fdc72950c0f4704 |
| `firmware/preloader_ram.bin` | 786432 | 88add679b7ad0f5ca08c57cadaff4844 |
| `backup/gpt.bin` | 90112 | a553927b5fc6e740ae26f1f783273fe7 |
| `work/vlabel.bin` | 34 | 7bd6e5913601dc6009d9a7ceb82caf6d |
| `work/zzz-marker3.rc` | 1342 | 71548208a29db2455941b516af65f8ac |
| `work/zzz-marker4.rc` | 1739 | c3d0d5c5019ac3011fbb6ab0f01a59b1 |
| `work/zzz-marker5.rc` | 1977 | f39a615bac73faec7fb0106153c8ed38 |
| `hwparam.json` | 223 | d7178e620e14a4e065c0fa301c723f1b |
| `.state` | 367 | 0a1fcc09987569ca0e959822bc6f03e5 |

## All images and dumps (path, size, mtime)

| Path | Bytes | Modified |
|---|---:|---|
| `./backup/boot_a.bin` | 8388608 | 2026-08-23 18:22 |
| `./backup/boot_a_full.bin` | 67108864 | 2026-08-23 19:00 |
| `./backup/boot_b.bin` | 8388608 | 2026-08-23 18:22 |
| `./backup/boot_para.bin` | 8388608 | 2026-08-23 18:23 |
| `./backup/dtbo_a.bin` | 8388608 | 2026-08-23 18:22 |
| `./backup/dtbo_b.bin` | 8388608 | 2026-08-23 18:22 |
| `./backup/expdb.bin` | 8388608 | 2026-08-23 18:23 |
| `./backup/expdb_fresh2.bin` | 20971520 | 2026-08-23 20:12 |
| `./backup/expdb_fresh3.bin` | 20971520 | 2026-08-23 22:08 |
| `./backup/expdb_fresh4.bin` | 20971520 | 2026-08-23 22:19 |
| `./backup/expdb_fresh5.bin` | 20971520 | 2026-08-23 22:30 |
| `./backup/expdb_fresh6.bin` | 20971520 | 2026-08-23 23:21 |
| `./backup/expdb_fresh7.bin` | 20971520 | 2026-08-23 23:27 |
| `./backup/expdb_fresh.bin` | 20971520 | 2026-08-23 19:11 |
| `./backup/flashinfo.bin` | 8388608 | 2026-08-23 18:23 |
| `./backup/frp.bin` | 8388608 | 2026-08-23 18:23 |
| `./backup_full/flash_0_to_userdata.bin` | 7449083904 | 2026-08-29 21:11 |
| `./backup_full/parts/boot_a.bin` | 67108864 | 2026-08-29 21:11 |
| `./backup_full/parts/boot_b.bin` | 67108864 | 2026-08-29 21:11 |
| `./backup_full/parts/boot_para.bin` | 1048576 | 2026-08-29 21:11 |
| `./backup_full/parts/cam_vpu1_a.bin` | 15728640 | 2026-08-29 21:11 |
| `./backup_full/parts/cam_vpu1_b.bin` | 15728640 | 2026-08-29 21:11 |
| `./backup_full/parts/cam_vpu2_a.bin` | 15728640 | 2026-08-29 21:11 |
| `./backup_full/parts/cam_vpu2_b.bin` | 15728640 | 2026-08-29 21:11 |
| `./backup_full/parts/cam_vpu3_a.bin` | 15728640 | 2026-08-29 21:11 |
| `./backup_full/parts/cam_vpu3_b.bin` | 15728640 | 2026-08-29 21:11 |
| `./backup_full/parts/dtbo_a.bin` | 8388608 | 2026-08-29 21:11 |
| `./backup_full/parts/dtbo_b.bin` | 8388608 | 2026-08-29 21:11 |
| `./backup_full/parts/expdb.bin` | 20971520 | 2026-08-29 21:11 |
| `./backup_full/parts/frp.bin` | 1048576 | 2026-08-29 21:11 |
| `./backup_full/parts/gz_a.bin` | 16777216 | 2026-08-29 21:11 |
| `./backup_full/parts/gz_b.bin` | 16777216 | 2026-08-29 21:11 |
| `./backup_full/parts/items.bin` | 2097152 | 2026-08-29 21:11 |
| `./backup_full/parts/lk_a.bin` | 2097152 | 2026-08-29 21:11 |
| `./backup_full/parts/lk_b.bin` | 1048576 | 2026-08-29 21:11 |
| `./backup_full/parts/logo.bin` | 8388608 | 2026-08-29 21:11 |
| `./backup_full/parts/md1img_a.bin` | 104857600 | 2026-08-29 21:11 |
| `./backup_full/parts/md1img_b.bin` | 104857600 | 2026-08-29 21:11 |
| `./backup_full/parts/md_udc.bin` | 23699456 | 2026-08-29 21:11 |
| `./backup_full/parts/metadata.bin` | 33554432 | 2026-08-29 21:11 |
| `./backup_full/parts/nvcfg.bin` | 33554432 | 2026-08-29 21:11 |
| `./backup_full/parts/nvdata.bin` | 67108864 | 2026-08-29 21:11 |
| `./backup_full/parts/nvram.bin` | 67108864 | 2026-08-29 21:11 |
| `./backup_full/parts/para.bin` | 524288 | 2026-08-29 21:11 |
| `./backup_full/parts/proinfo.bin` | 3145728 | 2026-08-29 21:11 |
| `./backup_full/parts/protect1.bin` | 8388608 | 2026-08-29 21:11 |
| `./backup_full/parts/protect2.bin` | 11395072 | 2026-08-29 21:11 |
| `./backup_full/parts/scp_a.bin` | 6291456 | 2026-08-29 21:11 |
| `./backup_full/parts/scp_b.bin` | 6291456 | 2026-08-29 21:11 |
| `./backup_full/parts/sec1.bin` | 2097152 | 2026-08-29 21:11 |
| `./backup_full/parts/seccfg.bin` | 8388608 | 2026-08-29 21:11 |
| `./backup_full/parts/spmfw_a.bin` | 1048576 | 2026-08-29 21:11 |
| `./backup_full/parts/spmfw_b.bin` | 1048576 | 2026-08-29 21:11 |
| `./backup_full/parts/sspm_a.bin` | 1048576 | 2026-08-29 21:11 |
| `./backup_full/parts/sspm_b.bin` | 1048576 | 2026-08-29 21:11 |
| `./backup_full/parts/super.bin` | 6442450944 | 2026-08-29 21:12 |
| `./backup_full/parts/tee_a.bin` | 5242880 | 2026-08-29 21:11 |
| `./backup_full/parts/tee_b.bin` | 6291456 | 2026-08-29 21:11 |
| `./backup_full/parts/vbmeta_a.bin` | 8388608 | 2026-08-29 21:11 |
| `./backup_full/parts/vbmeta_b.bin` | 8388608 | 2026-08-29 21:11 |
| `./backup_full/parts/vbmeta_system_a.bin` | 8388608 | 2026-08-29 21:11 |
| `./backup_full/parts/vbmeta_system_b.bin` | 8388608 | 2026-08-29 21:11 |
| `./backup_full/parts/vbmeta_vendor_a.bin` | 11534336 | 2026-08-29 21:11 |
| `./backup_full/parts/vbmeta_vendor_b.bin` | 14680064 | 2026-08-29 21:11 |
| `./backup_full/parts/vendor_boot_a.bin` | 67108864 | 2026-08-29 21:11 |
| `./backup_full/parts/vendor_boot_b.bin` | 67108864 | 2026-08-29 21:11 |
| `./backup/gpt.bin` | 90112 | 2026-08-23 18:22 |
| `./backup/gz_a.bin` | 8388608 | 2026-08-23 18:23 |
| `./backup/gz_b.bin` | 8388608 | 2026-08-23 18:23 |
| `./backup/lk_a.bin` | 8388608 | 2026-08-23 18:22 |
| `./backup/lk_b.bin` | 8388608 | 2026-08-23 18:22 |
| `./backup/logo.bin` | 8388608 | 2026-08-23 18:23 |
| `./backup/md1img_a.bin` | 8388608 | 2026-08-23 18:23 |
| `./backup/md1img_b.bin` | 8388608 | 2026-08-23 18:23 |
| `./backup/metadata.bin` | 8388608 | 2026-08-23 18:23 |
| `./backup/nvcfg.bin` | 8388608 | 2026-08-23 18:23 |
| `./backup/nvdata.bin` | 8388608 | 2026-08-23 18:23 |
| `./backup/nvram.bin` | 8388608 | 2026-08-23 18:23 |
| `./backup/otp.bin` | 8388608 | 2026-08-23 18:23 |
| `./backup/para.bin` | 8388608 | 2026-08-23 18:23 |
| `./backup/para_fresh.bin` | 524288 | 2026-08-23 19:11 |
| `./backup/proinfo.bin` | 8388608 | 2026-08-23 18:23 |
| `./backup/protect1.bin` | 8388608 | 2026-08-23 18:23 |
| `./backup/protect2.bin` | 8388608 | 2026-08-23 18:23 |
| `./backup/scp_a.bin` | 8388608 | 2026-08-23 18:23 |
| `./backup/scp_b.bin` | 8388608 | 2026-08-23 18:23 |
| `./backup/sec1.bin` | 8388608 | 2026-08-23 18:23 |
| `./backup/seccfg.bin` | 8388608 | 2026-08-23 18:23 |
| `./backup/spmfw_a.bin` | 8388608 | 2026-08-23 18:23 |
| `./backup/spmfw_b.bin` | 8388608 | 2026-08-23 18:23 |
| `./backup/sspm_a.bin` | 8388608 | 2026-08-23 18:23 |
| `./backup/sspm_b.bin` | 8388608 | 2026-08-23 18:23 |
| `./backup/super.bin` | 6442450944 | 2026-08-23 18:51 |
| `./backup/tee_a.bin` | 8388608 | 2026-08-23 18:22 |
| `./backup/tee_b.bin` | 8388608 | 2026-08-23 18:23 |
| `./backup/vbmeta_a.bin` | 8388608 | 2026-08-23 18:22 |
| `./backup/vbmeta_b.bin` | 8388608 | 2026-08-23 18:22 |
| `./backup/vbmeta_system_a.bin` | 8388608 | 2026-08-23 18:22 |
| `./backup/vbmeta_system_b.bin` | 8388608 | 2026-08-23 18:22 |
| `./backup/vbmeta_vendor_a.bin` | 8388608 | 2026-08-23 18:22 |
| `./backup/vbmeta_vendor_b.bin` | 8388608 | 2026-08-23 18:22 |
| `./backup/vendor_boot_a.bin` | 8388608 | 2026-08-23 18:22 |
| `./backup/vendor_boot_a_verify.bin` | 67108864 | 2026-08-23 19:04 |
| `./backup/vendor_boot_b.bin` | 8388608 | 2026-08-23 18:22 |
| `./downloads/lineage-20.0-20251021-UNOFFICIAL-arm64_bvS.img.gz` | 11399168 | 2026-08-29 21:13 |
| `./firmware/gsi_a12_arm64ab.img` | 2427691008 | 2026-08-26 23:20 |
| `./firmware/gsi_a12_arm64ab.img.xz` | 861047604 | 2026-08-23 19:28 |
| `./firmware/gsi_aosp_userdebug.img` | 1804304384 | 2026-08-24 21:31 |
| `./firmware/gsi_aosp_userdebug.img.gz` | 934336717 | 2026-08-24 21:31 |
| `./firmware/gsi_td_arm64ab.img` | 2147311616 | 2026-08-23 20:43 |
| `./firmware/gsi_td_arm64ab.img.xz` | 753229200 | 2026-08-23 20:43 |
| `./firmware/preloader_gfh.bin` | 284724 | 2026-08-23 17:44 |
| `./firmware/preloader_hdr.bin` | 64 | 2026-08-23 17:40 |
| `./firmware/preloader_ram.bin` | 786432 | 2026-08-23 17:40 |
| `./firmware/system_b.img` | 97751040 | 2026-08-23 18:54 |
| `./firmware/vbmeta_disabled3.img` | 4096 | 2026-08-23 15:27 |
| `./firmware/vbmeta_disabled.img` | 4096 | 2026-08-23 15:27 |
| `./firmware/vendor_a.img` | 631328768 | 2026-08-23 18:54 |
| `./work/adbkeys_only.cpio.gz` | 675 | 2026-08-24 22:56 |
| `./work/boot.img` | 8388608 | 2026-08-23 19:00 |
| `./work/bootmod/boot_adb2.img` | 26609664 | 2026-08-23 22:11 |
| `./work/bootmod/boot_adb.img` | 26609664 | 2026-08-23 20:59 |
| `./work/bootmod/boot_adbkeys2.img` | 26601472 | 2026-08-24 20:44 |
| `./work/bootmod/boot_adbkeys.img` | 26603520 | 2026-08-24 20:38 |
| `./work/bootmod/boot_forceboot.img` | 26603520 | 2026-08-26 22:20 |
| `./work/bootmod/boot_goodkeys.img` | 26603520 | 2026-08-24 22:15 |
| `./work/bootmod/boot_keys_perm.img` | 26603520 | 2026-08-24 22:46 |
| `./work/bootmod/boot_perm2.img` | 26609664 | 2026-08-24 21:09 |
| `./work/bootmod/boot_permcmdline.img` | 26603520 | 2026-08-26 20:38 |
| `./work/bootmod/boot_permissive.img` | 26601472 | 2026-08-24 20:55 |
| `./work/bootmod/boot_pristine_keys.img` | 26662912 | 2026-08-24 22:56 |
| `./work/bootmod/rd_keys2.gz` | 11451599 | 2026-08-24 20:44 |
| `./work/bootmod/rd_keys.gz` | 11453823 | 2026-08-24 20:38 |
| `./work/bootmod/rd_mod2.gz` | 11458805 | 2026-08-23 22:11 |
| `./work/bootmod/rd_mod.gz` | 11458844 | 2026-08-23 20:59 |
| `./work/bootmod/rd_test.gz` | 11452558 | 2026-08-24 20:38 |
| `./work/custom_super.bin` | 6442450944 | 2026-08-23 23:51 |
| `./work/dtb_pola.img` | 127204 | 2026-08-23 19:04 |
| `./work/expdb10.bin` | 20971520 | 2026-08-25 23:12 |
| `./work/expdb11.bin` | 20971520 | 2026-08-26 19:06 |
| `./work/expdb12.bin` | 20971520 | 2026-08-26 19:20 |
| `./work/expdb13.bin` | 20971520 | 2026-08-26 19:32 |
| `./work/expdb14.bin` | 20971520 | 2026-08-26 20:33 |
| `./work/expdb15.bin` | 20971520 | 2026-08-26 20:42 |
| `./work/expdb16.bin` | 20971520 | 2026-08-26 21:45 |
| `./work/expdb17.bin` | 20971520 | 2026-08-26 21:56 |
| `./work/expdb18.bin` | 20971520 | 2026-08-27 19:04 |
| `./work/expdb19.bin` | 20971520 | 2026-08-27 20:03 |
| `./work/expdb20.bin` | 20971520 | 2026-08-27 21:24 |
| `./work/expdb21.bin` | 20971520 | 2026-08-28 20:51 |
| `./work/expdb22.bin` | 20971520 | 2026-08-28 21:38 |
| `./work/expdb8.bin` | 20971520 | 2026-08-24 19:30 |
| `./work/expdb9.bin` | 20971520 | 2026-08-25 22:00 |
| `./work/gsi_a12_patched.img` | 2393171352 | 2026-08-26 23:22 |
| `./work/gsi_a12_patched_kernbootstrap.img` | 2427691008 | 2026-08-27 20:30 |
| `./work/gsi_earlyadb.img` | 2427691008 | 2026-08-28 21:00 |
| `./work/gsi_nouv.img` | 2427691008 | 2026-08-29 13:05 |
| `./work/gsi_tail_ref.bin` | 4194304 | 2026-08-23 19:42 |
| `./work/gsi_verify.bin` | 8388608 | 2026-08-23 19:40 |
| `./work/gsi_verify_tail.bin` | 4194304 | 2026-08-23 19:42 |
| `./work/gsi_zygotedbg.img` | 2427691008 | 2026-08-29 12:39 |
| `./work/md_udc_after.bin` | 23699456 | 2026-08-28 22:54 |
| `./work/md_udc.bin` | 23699456 | 2026-08-28 21:24 |
| `./work/md_udc_fsck_test.bin` | 23699456 | 2026-08-28 21:34 |
| `./work/md_udc_m10.bin` | 23699456 | 2026-08-29 12:36 |
| `./work/md_udc_m11.bin` | 23699456 | 2026-08-29 13:04 |
| `./work/md_udc_m4.bin` | 23699456 | 2026-08-29 01:41 |
| `./work/md_udc_m5.bin` | 23699456 | 2026-08-29 11:01 |
| `./work/md_udc_m6.bin` | 23699456 | 2026-08-29 11:17 |
| `./work/md_udc_m7.bin` | 23699456 | 2026-08-29 11:41 |
| `./work/md_udc_m8.bin` | 23699456 | 2026-08-29 11:52 |
| `./work/md_udc_m9.bin` | 23699456 | 2026-08-29 12:18 |
| `./work/md_udc_markers2.bin` | 23699456 | 2026-08-29 00:42 |
| `./work/md_udc_markers3.bin` | 23699456 | 2026-08-29 01:05 |
| `./work/md_udc_markers.bin` | 23699456 | 2026-08-29 00:31 |
| `./work/newregion.bin` | 655360 | 2026-08-23 22:49 |
| `./work/para_after_v3.bin` | 524288 | 2026-08-28 22:56 |
| `./work/para_after_wipe.bin` | 524288 | 2026-08-28 21:57 |
| `./work/para_normal.bin` | 524288 | 2026-08-24 23:02 |
| `./work/para_now.bin` | 524288 | 2026-08-28 21:40 |
| `./work/para_recovery.bin` | 524288 | 2026-08-24 22:50 |
| `./work/ramdisk_pristine_plus_keys.gz` | 11512745 | 2026-08-24 22:56 |
| `./work/ramoops.bin` | 917504 | 2026-08-23 19:19 |
| `./work/rd_good_keys.gz` | 11452494 | 2026-08-24 22:15 |
| `./work/selabel.bin` | 26 | 2026-08-28 21:00 |
| `./work/super_meta.bin` | 8388608 | 2026-08-28 21:22 |
| `./work/system_a.img` | 3360964608 | 2026-08-23 19:22 |
| `./work/vbmeta_blank3.img` | 4096 | 2026-08-24 23:02 |
| `./work/vendor_a_adb.img` | 631328768 | 2026-08-24 19:36 |
| `./work/vendor_a_adbonly.img` | 631328768 | 2026-08-24 21:57 |
| `./work/vendor_a_nofbe.img` | 631328768 | 2026-08-29 13:22 |
| `./work/vendor_bisect.img` | 631328768 | 2026-08-29 11:04 |
| `./work/vendor_boot_e2fsck.img` | 2277376 | 2026-08-24 21:53 |
| `./work/vendor_boot_fsfix.img` | 2285568 | 2026-08-24 21:47 |
| `./work/vendor_boot_noavb.img` | 2281472 | 2026-08-28 23:20 |
| `./work/vendor_boot_nofbe.img` | 1409024 | 2026-08-23 22:22 |
| `./work/vendor_boot_noproduct.img` | 2281472 | 2026-08-28 23:04 |
| `./work/vendor_boot_permcfg.img` | 2281472 | 2026-08-25 22:09 |
| `./work/vendor_boot_rebuilt.img` | 1409024 | 2026-08-23 19:03 |
| `./work/vendor_dataflags.img` | 631328768 | 2026-08-29 11:24 |
| `./work/vendor_earlyadb3.img` | 631328768 | 2026-08-28 22:31 |
| `./work/vendor_earlyadb.img` | 631328768 | 2026-08-28 22:04 |
| `./work/vendor_final.img` | 631328768 | 2026-08-29 13:52 |
| `./work/vendor_gles.img` | 631328768 | 2026-08-29 20:21 |
| `./work/vendor_marker2.img` | 631328768 | 2026-08-29 00:34 |
| `./work/vendor_marker3.img` | 631328768 | 2026-08-29 00:46 |
| `./work/vendor_marker.img` | 631328768 | 2026-08-28 23:42 |
| `./work/vendor_nokmwait.img` | 631328768 | 2026-08-29 01:10 |
| `./work/vendor_nowait.img` | 631328768 | 2026-08-29 01:43 |
| `./work/vendor_odsign.img` | 631328768 | 2026-08-29 13:22 |
| `./work/vendor_or0.img` | 631328768 | 2026-08-29 14:52 |
| `./work/vendor_ramdisk2.cpio.gz` | 1276717 | 2026-08-23 22:22 |
| `./work/vendor_ramdisk.cpio.gz` | 1276783 | 2026-08-23 19:03 |
| `./work/vendor_ramdisk_e2fsck.cpio.gz` | 2144989 | 2026-08-24 21:53 |
| `./work/vendor_ramdisk_fsfix.cpio.gz` | 2150834 | 2026-08-24 21:47 |
| `./work/vendor_ramdisk_noavb.cpio.gz` | 2145006 | 2026-08-28 23:20 |
| `./work/vendor_ramdisk_noproduct.cpio.gz` | 2145031 | 2026-08-28 23:04 |
| `./work/vendor_readback3.img` | 631328768 | 2026-08-28 23:02 |
| `./work/vendor_readback.img` | 631328768 | 2026-08-24 20:25 |
| `./work/vendor_stage2.img` | 631328768 | 2026-08-29 11:54 |
| `./work/verify_nofbe/boot_a.bin` | 67108864 | 2026-08-24 19:14 |
| `./work/verify_nofbe/vendor_boot_a.bin` | 67108864 | 2026-08-24 19:14 |
| `./work/verify_pathA2/system_a_start.bin` | 16777216 | 2026-08-27 20:39 |
| `./work/verify_pathA/system_a_start.bin` | 16777216 | 2026-08-27 18:44 |
| `./work/vlabel.bin` | 34 | 2026-08-28 22:04 |

## Totals

- files: 225
- bytes: 62.2 GB
