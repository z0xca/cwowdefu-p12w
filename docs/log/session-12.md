# Log — session 12 (2026-08-29): THE HANG IS LOCATED

**Validity: HISTORICAL, METHOD STILL GOOD.** This session located the hang but not its cause; the
cause is in session 13. The marker technique it developed is folded into
`docs/03-observability.md`, and its narrowing of the hang to `StartStorageManagerService` is the
step that made session 13's root cause findable.

---

# ============================================================================
# SECTION 26 — 2026-08-29 (session 12). *** THE HANG IS LOCATED. *** 25j WAS WRONG.
# ============================================================================
READ THIS FIRST. It supersedes 25i/25j/25k and most of 24.

## 26a. *** THE MARKER TECHNIQUE — THIS IS HOW TO DEBUG THIS DEVICE ***
There is no console for a hang (24a) and no adb, but /metadata (md_udc) is first_stage_mounted
and can be read back offline. init's `write` command creates files. So init can drop a breadcrumb
per boot stage, and you read them with mtkclient. NO USB, NO console, NO adb needed.
Put this in the VENDOR image at /etc/init/zzz-marker.rc (602 MB write, not the GSI's 2.4 GB):
    on init            -> write /metadata/MARK_1_init 1
    on early-fs        -> write /metadata/MARK_2_earlyfs 1
    on fs              -> write /metadata/MARK_3_fs 1
    on post-fs         -> write /metadata/MARK_4_postfs 1
    on late-fs         -> write /metadata/MARK_5_latefs 1
    on post-fs-data    -> write /metadata/MARK_6_postfsdata 1
    on boot            -> write /metadata/MARK_7_boot 1
  plus `on property:init.svc.<name>=running|stopped` probes for individual services.
Read back:  mtk ro 0x7688000 0x169a000 work/md_udc_X.bin
            debugfs -R "ls -p /" work/md_udc_X.bin | tr "/" "\n" | grep MARK_
File attrs that work: mode 0644, uid/gid 0, security.selinux = u:object_r:vendor_configs_file:s0
(34 B WITH trailing NUL — use `ea_set -f <file>`; copy the label from an existing vendor rc).
CAVEAT: a blocked init cannot execute QUEUED property-trigger actions either, so absent
init.svc.* markers do NOT prove a service never started — they may just mean init was stuck.

## 26b. RESULT: init reaches `on post-fs` and blocks entering `on late-fs`
Three independent marker runs, all identical:
    MARK_1_init MARK_2_earlyfs MARK_3_fs MARK_4_postfs   present
    MARK_5_latefs and everything after                    ABSENT
MARK_4 comes from OUR vendor rc, which parses last, so ALL post-fs blocks completed —
including vendor's `on post-fs` USB gadget setup (so vendor.usb.vid WAS set, and the
early-adb rc of 25f/25i failed for its own reasons, not because it was never reached).
=> 25j ("second-stage init is not running / first-stage stall") is REFUTED. Second-stage init
   runs fine through four stages. Do not chase first-stage theories.

## 26c. *** THE BLOCKER: vendor's own `on late-fs` ***
/vendor/etc/init/hw/init.mt6771.rc (and identical init.mt8788.rc), line ~131:
    on late-fs
        write /proc/bootprof "INIT:late-fs"
        wait_for_prop hwservicemanager.ready "true"    <-- BLOCKS, NO TIMEOUT
        exec_start wait_for_keymaster                  <-- BLOCKS until the process exits
        write /proc/bootprof "INIT:Mount_START --late"
        mount_all /vendor/etc/fstab.mt6771 --late
Both commands block init's action queue indefinitely. This is why nothing after post-fs ever runs
and why no console/BCB/USB evidence ever appeared: init is simply parked.
EXPERIMENT 1: commented out `exec_start wait_for_keymaster` only -> MARK_5 STILL ABSENT.
  Therefore the block is the line BEFORE it: `wait_for_prop hwservicemanager.ready "true"`.
  hwservicemanager never becomes ready on this stack. That is a significant fact in its own
  right: no HAL can come up without it, which may reframe the whole TEE story of 18a.
EXPERIMENT 2 (BUILT, NOT YET FLASHED): both lines commented out, plus probes
  init.svc.hwservicemanager=running/stopped and hwservicemanager.ready=true.
  -> work/vendor_nowait.img  (631328768 B, e2fsck clean, both patches verified in-image,
     marker rc verified byte-identical, labels correct)

## 26d. STATE AT END OF SESSION 12
  boot_a        = work/bootmod/boot_goodkeys.img (adb_keys, no force_normal_boot)
  vendor_boot_a = work/vendor_boot_noavb.img  (product first_stage_mount REMOVED;
                  system line stripped of avb=vbmeta_system and avb_keys=)
  vendor        = work/vendor_nokmwait.img (markers + keymaster wait removed)
  system_a      = work/gsi_earlyadb.img (sepolicy patch + early-adb rc)
  para/BCB      = cleared;  /data = freshly formatted by recovery;  lk_crash = gone
  Behaviour     = boots, logo, no USB, no reboot; init parked in vendor late-fs
  New artifacts = work/md_udc_markers{,2,3}.bin, work/md_udc_m4.bin, work/super_meta.bin,
                  work/md_udc.bin + md_udc_after.bin (pre/post factory wipe),
                  work/vendor_nowait.img (READY TO FLASH), work/zzz-marker3.rc

## 26e. NEXT STEP — one flash, already prepared
  1. udev rule check (23d.1) — it dies on every laptop reboot.
  2. Flash: mtk wo 0x111400000 0x25A15000 work/vendor_nowait.img
     (device OFF and UNPLUGGED before starting mtk — see 23d.2/23d.3)
  3. Boot: cable OUT -> Power -> plug USB ~30 s after logo -> hands off 5 min.
  4. Force off, then read: mtk ro 0x7688000 0x169a000 work/md_udc_m5.bin
     debugfs -R "ls -p /" work/md_udc_m5.bin | tr "/" "\n" | grep MARK_
  EXPECTED READINGS:
     MARK_5/6/7 appear      -> the waits WERE the whole blocker; boot proceeds; check for adb
     MARK_5 only            -> now blocked in mount_all --late (next thing in that block)
     MARK_J/K/L present     -> tells us whether hwservicemanager starts at all
     still only MARK_1..4   -> something else in late-fs; bisect further with more markers
