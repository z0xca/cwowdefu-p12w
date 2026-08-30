# Log — session 11 (2026-08-28): observability attempt, BCB channel, wrong deductions

**Validity: TWO GOOD FINDS, TWO WRONG DEDUCTIONS.** Good: 24a (a hanging boot never reaches expdb)
and 25a (the BCB in `para` is a working diagnostic channel). Wrong: 24d/24g ("stall is before
post-fs") refuted by 25b, and 25j ("second-stage init is not running") refuted by session 12.
24f (four hypotheses eliminated with evidence) is solid and folded into `docs/05-eliminated.md`.

---

# ============================================================================
# SECTION 24 — 2026-08-28 (session 11). OBSERVABILITY ATTEMPT + TWO CORRECTIONS.
# ============================================================================
READ AFTER 23. Contains two corrections that invalidate earlier method.

## 24a. *** CORRECTION: A HANGING BOOT'S CONSOLE IS NEVER SAVED TO EXPDB ***
Section 18c.6 said "let it reach the logo once more and LK copies the console into expdb".
THAT IS WRONG and it has wasted several sessions. Confirmed twice this session:
after a hang + force-off + a deliberate LK pass, work/expdb21.bin contains NO second-stage
record at all (only an archived first_stage@2971682, below the ring start).
MECHANISM: LK copies ram_console into expdb only on an ABNORMAL boot
(`RAM_CONSOLE detect abnormal boot exp_type:0x6`). A clean PMIC long-press force-off is NOT
abnormal, so nothing is flushed. Every console we ever captured came from a boot that ended in
a SELF-REBOOT (`init: Reboot start`) or an exception.
=> YOU CANNOT DEBUG A HANG VIA EXPDB ON THIS DEVICE. Only self-rebooting failures are visible.

## 24b. *** CORRECTION: SELINUX PERMISSIVE CAN NEVER BE ENABLED HERE ***
Evidence: work/bootmod/rd/default.prop (the BOOT ramdisk, which first-stage init reads) has
    ro.build.type=user     ro.secure=1     ro.debuggable=0
while the GSI /system/build.prop has ro.build.type=userdebug, ro.debuggable=1.
Android init only honours androidboot.selinux=permissive when built for eng/userdebug
(ALLOW_PERMISSIVE_SELINUX). First-stage init runs against the USER-build ramdisk props.
This matches the hard data: across 20+ captures, `permissive=1` appears ZERO times and
`permissive=0` appears in every capture that has any avc record.
=> PATH B (23e) IS DEAD, not merely untried. Do not build more permissive images of any kind
   (cmdline or bootconfig). The sepolicy patch is the only viable SELinux lever.

## 24c. EARLY-ADB INSTRUMENTATION — BUILT, FLASHED, DID NOT FIRE
Goal: make adb come up BEFORE the stall so a hung boot is still debuggable.
Mechanism discovered by reading the actual rc files (not guessed):
  - vendor /vendor/etc/init/hw/init.mt6771.usb.rc `on post-fs` creates the ENTIRE gadget
    scaffolding: /config/usb_gadget/g1, all functions incl ffs.adb, and
    `mount functionfs adb /dev/usb-ffs/adb uid=2000,gid=2000`
  - it only ENABLES it in `on boot`: setprop sys.usb.configfs 1 / vendor.usb.controller "usb0"
  - /system/etc/init/hw/init.usb.configfs.rc then does:
        on property:sys.usb.config=adb && property:sys.usb.configfs=1  -> start adbd
        on property:sys.usb.ffs.ready=1 && ... -> symlink ffs.adb, write UDC
So everything adb needs exists by `post-fs`; only two properties are withheld until `on boot`.
BUILT: work/gsi_earlyadb.img (2427691008 B = 0x90B3A000) — a copy of
work/gsi_a12_patched_kernbootstrap.img plus /system/etc/init/zzz-earlyadb.rc:
        on property:vendor.usb.vid=0x0E8D
            setprop sys.usb.ffs.aio_compat 1
            setprop vendor.usb.controller "usb0"
            setprop sys.usb.controller "usb0"
            setprop sys.usb.configfs 1
            setprop sys.usb.config adb
  (trigger chosen so init queues it until vendor's post-fs block completes)
  File verified in-image: inode 6681, mode 0644, uid/gid 0, 793 B, content byte-identical,
  security.selinux = "u:object_r:system_file:s0\000" (26 B, matches keystore2.rc exactly).
  e2fsck clean; sepolicy patch still present; size exact.
FLASHED CLEANLY: mtk wo 0x3c100000 0x90b3a000 work/gsi_earlyadb.img — full write, 0 disconnects.
RESULT: booted with boot_forceboot.img (cmdline: bootopt=... buildvariant=user
androidboot.force_normal_boot=1). After 7 minutes: ZERO USB enumeration of any kind — not even
the vendor KPOC/HID gadget. adb never appeared.

## 24d. WHAT 24c IMPLIES — THE STALL IS PROBABLY IN FIRST-STAGE INIT
/system/etc/init/*.rc is parsed only by SECOND-STAGE init. If our rc never fired, second-stage
init likely never got to post-fs — i.e. the boot dies EARLIER than the keymaster/TEE chain of 18a.
That is consistent with 20c ("first-stage init starts but stalls in the mount/SELinux path").
CONSEQUENCE: the TEE/keymaster root cause in 18a was captured from a DIFFERENT configuration
(FBE-stripped vendor, no force_normal_boot). It may not describe what the CURRENT image stack does.
Do not assume 18a is the active failure until it is re-observed on the current stack.
NEXT INSTRUMENTATION MUST GO IN FIRST STAGE (vendor_boot ramdisk / boot ramdisk), not /system.

## 24e. STATE AT END OF SESSION 11
  boot_a        = work/bootmod/boot_forceboot.img (force_normal_boot=1, no permissive)
  vendor_boot_a = work/vendor_boot_permcfg.img (bootconfig permissive — INERT, see 22a)
  vendor        = work/vendor_a_nofbe.img (FBE stripped)
  system_a      = work/gsi_earlyadb.img (patched sepolicy + early-adb rc) — VERIFIED WRITTEN
  para          = normal boot
  Battery was 4156-4274 mV earlier today (healthy).
  Boot result: logo, no USB of any kind for 7+ minutes, no self-reboot.
  Captures: work/expdb18..21.bin. expdb18/19 hold a RECOVERY-boot console at 19154358
            (not a GSI boot). expdb21 holds no new Android record at all.

## 24f. FOUR HYPOTHESES ELIMINATED (session 11, all with evidence)
  1. SUPER METADATA CORRUPT — NO. Read live metadata (mtk ro 0x3c000000 0x800000 -> work/super_meta.bin),
     lpdump is clean: metadata v10.2, virtual_ab_device, system_a = 4741584 sectors @2048
     (= 2427691008 B = 0x90B3A000, EXACTLY the GSI image size — someone resized it to match),
     vendor_a = 1233064 @6987776 (original), system_b = 190920 @6795264. Mappable and consistent.
  2. GSI IMAGE BAD — NO. work/gsi_earlyadb.img e2fsck-clean, sepolicy patch present, size exact,
     and the on-device read-back of the first 16 MB matched the source byte-for-byte.
  3. STALE VIRTUAL A/B SNAPSHOTS IN /metadata — NO. md_udc read for the FIRST TIME this session
     (mtk ro 0x7688000 0x169a000 -> work/md_udc.bin, 23699456 B). Valid ext4, 36 files.
     /ota/snapshots is EMPTY. Only leftover is /vold/metadata_encryption/tmp (harmless, FBE stripped).
     NOTE: journal is unrecovered ("skipping journal recovery"), but there is no stale state to hang on.
  4. /metadata NEVER BACKED UP — now fixed: work/md_udc.bin is the first ever capture of it.

## 24g. *** DEDUCTION: THE STALL IS BEFORE `on post-fs` ***
Init stage order: on init -> on early-fs -> on fs -> on post-fs -> on late-fs -> on post-fs-data -> on boot
  - wait_for_keymaster (the 18a chain) runs at `on late-fs`
  - vendor sets vendor.usb.vid at the START of its `on post-fs` block
  - our zzz-earlyadb.rc triggers on that property
If the failure were the keymaster chain, post-fs would have completed, the trigger would have fired,
and adb would have come up. adb NEVER came up (7 min, zero USB of any kind).
=> THE CURRENT STACK DIES EARLIER THAN post-fs, therefore EARLIER THAN the 18a TEE/keymaster chain.
   18a was captured on a DIFFERENT stack (FBE-stripped vendor, no force_normal_boot) and does NOT
   describe the present failure. Stop reasoning from it until it is re-observed on this stack.

## 24h. NEXT: MOVE INSTRUMENTATION TO `on init` (self-contained gadget setup)
zzz-earlyadb.rc must not depend on vendor's post-fs block. Copy vendor's gadget scaffolding from
/vendor/etc/init/hw/init.mt6771.usb.rc (its `on post-fs` block, ~35 lines: mkdir /dev/usb-ffs,
mkdir /config/usb_gadget/g1, idVendor/bcdDevice/bcdUSB, strings/0x409, the functions incl ffs.adb,
configs/b.1, MaxPower, os_desc symlink, and `mount functionfs adb /dev/usb-ffs/adb uid=2000,gid=2000`)
into our own `on init` block, then set sys.usb.configfs=1 / sys.usb.controller=usb0 /
sys.usb.config=adb in the same block. Requires configfs to be mounted (init does this early).
If adb then comes up on a hung boot, the failure becomes directly observable for the first time.
CAVEAT: /system/etc/init/*.rc is still only parsed by SECOND-STAGE init. If the stall is in
FIRST-stage (before switch_root), no /system rc can help and instrumentation must go into the
vendor_boot ramdisk instead — but first-stage init parses no rc files at all, so that would mean
patching binaries or bisecting with `fastboot boot` RAM images.

# ============================================================================
# SECTION 25 — 2026-08-28 late. BCB IS A DIAGNOSTIC CHANNEL. 24g WAS WRONG.
# ============================================================================

## 25a. *** THE BCB IN `para` IS A WORKING DIAGNOSTIC CHANNEL — USE IT ***
`para` (GPT offset 0x108000, length 0x80000) holds the bootloader control block. When init gives
up it writes the failure REASON there. Read it with a 512 KB read, no boot required:
    mtk ro 0x108000 0x80000 work/para_now.bin
    od -A d -c -N 32 work/para_now.bin          # BCB command[32]
    head -c 2048 work/para_now.bin | strings -n 3
UNLIKE expdb this is NOT a ring and does NOT get evicted, and unlike the kernel console it
survives a hang-then-force-off. This is the most reliable observability we have found.

## 25b. *** CORRECTION: 24g/24d WERE WRONG — THE BOOT DOES REACH post-fs-data ***
Read of the live para on 2026-08-28 returned:
    boot-recovery
    recovery
    --prompt_and_wipe_data
    --reason=init_user0_failed
`init_user0` runs in `on post-fs-data`, i.e. AFTER post-fs. So the claim in 24d/24g that the boot
dies before post-fs is REFUTED. The 18a TEE/keystore chain is still the live failure, not superseded.
WHY 24g's reasoning failed: it assumed the early-adb rc not firing proved we never reached post-fs.
In fact that boot was routed to RECOVERY by this very BCB, so /system/etc/init/*.rc was never parsed.
The BCB had been silently forcing every boot to recovery — that, not lk_crash, was the routing cause
(lk_crash is now absent entirely: 0 hits in expdb22, previously present in expdb15/16/17).

## 25c. FACTORY WIPE FROM RECOVERY — CHANGED THE FAILURE MODE
Ran recovery's "Wipe data / factory reset" (safe: the device has never completed a boot, and /data
had already been erased several times). Recovery formats /data with its own tooling rather than our
raw erases, and clears the BCB after acting.
RESULT, measured via the BCB:
    before wipe : BCB = boot-recovery / --reason=init_user0_failed   (fail fast, ~12 s, then recovery)
    after  wipe : BCB = ALL ZEROS                                     (boot hangs ~5 min, no reason written)
INTERPRETATION: init_user0 no longer fails — a freshly formatted /data mounts — so the boot gets
past post-fs-data and now STALLS somewhere that hangs instead of failing. That is consistent with
wait_for_keymaster (18b), which blocks rather than erroring out.
=> The factory wipe is a REAL improvement and should be kept. Do not re-erase /data with raw writes.

## 25d. STILL UNEXPLAINED
The early-adb rc (24c) did not bring adb up on this boot either, even though its trigger
(vendor.usb.vid, set in vendor's `on post-fs`) precedes the keymaster wait. Possibilities, untested:
  - sys.usb.controller value: we set "usb0" (copied from vendor's `on boot`
    `setprop vendor.usb.controller "usb0"`). If the real UDC name differs, the UDC write fails
    silently and nothing enumerates. Check the actual UDC name: it is whatever /sys/class/udc holds.
  - the rc may not be parsed at all if /system is mounted later than assumed.
  - the stall may be before vendor's post-fs after all (but 25b argues against that).

## 25e. STATE
  boot_a        = boot_goodkeys.img (no force_normal_boot, has /adb_keys)
  vendor_boot_a = vendor_boot_permcfg.img (e2fsck present; bootconfig permissive INERT, see 22a)
  vendor        = vendor_a_nofbe.img (FBE stripped)
  system_a      = gsi_earlyadb.img (sepolicy patch + early-adb rc)
  para/BCB      = CLEARED (all zeros) — device no longer force-routes to recovery
  /data         = freshly formatted by recovery
  lk_crash      = gone
  Behaviour     = boots, hangs on logo ~5 min+, no USB, no BCB reason written
  New captures  = work/expdb22.bin, work/para_now.bin (pre-wipe BCB), work/para_after_wipe.bin,
                  work/md_udc.bin (first ever /metadata capture), work/super_meta.bin

## 25f. EARLY-ADB v2 (acm_cnt fix) — ALSO DID NOT FIRE
Root cause of v1's failure was identified precisely by reading vendor's own rc:
/vendor/etc/init/hw/init.mt6771.usb.rc gates the UDC write on FOUR properties:
    on property:sys.usb.ffs.ready=1 && property:sys.usb.config=adb
       && property:vendor.usb.acm_cnt=0 && property:sys.usb.configfs=1
           symlink /config/usb_gadget/g1/functions/ffs.adb .../configs/b.1/f1
           write /config/usb_gadget/g1/UDC ${vendor.usb.controller}
v1 set configfs/controller/config but NOT vendor.usb.acm_cnt, so the condition never matched and
the UDC was never written -> nothing enumerates. (Note vendor writes UDC from
${vendor.usb.controller}; the GSI's init.usb.configfs.rc uses ${sys.usb.controller}. Set BOTH.)
v2 (work/zzz-earlyadb-v2.rc) replicates vendor's entire `on boot` USB property block:
    sys.usb.ffs.aio_compat 1 / vendor.usb.controller usb0 / sys.usb.controller usb0 /
    vendor.usb.acm_cnt 0 / vendor.usb.acm_port0 "" / vendor.usb.acm_port1 "" /
    vendor.usb.acm_enable 0 / sys.usb.configfs 1 / sys.usb.config adb
Placed in VENDOR this time (602 MB write instead of the GSI's 2.4 GB):
    work/vendor_earlyadb.img = vendor_a_nofbe.img + /etc/init/zzz-earlyadb.rc
    inode 2785, mode 0644, uid/gid 0, 901 B, content verified,
    security.selinux = "u:object_r:vendor_configs_file:s0\000" (34 B, matches the reference rc)
    e2fsck clean, size exactly 631328768
FLASHED CLEANLY (mtk wo 0x111400000 0x25A15000, no disconnects).
RESULT: booted, sat on logo 7+ minutes, ZERO USB enumeration, no adb. Same as v1.

## 25g. WHAT THIS NARROWS TO
Two remaining explanations for the instrumentation never firing:
  A. The stall is BEFORE vendor's `on post-fs`, so vendor.usb.vid is never set and the property
     trigger never runs. (Pre-wipe evidence in 25b showed the boot reaching post-fs-data, but that
     was a DIFFERENT /data state; post-wipe behaviour changed from fail-fast to hang, so how far it
     gets now is unknown.)
  B. The rc is parsed but something else in the chain still fails silently (e.g. ffs.ready never
     set because adbd does not start, so the UDC write condition never becomes true).
     NOTE: `start adbd` comes from the GSI's init.usb.configfs.rc on sys.usb.config=adb; if adbd
     fails to start, sys.usb.ffs.ready stays 0 and the gadget never binds. This is the more likely
     of the two and is NOT yet ruled out.
NEXT ITERATION IF CONTINUING: drop the property trigger and use `on init` (or `on early-init`) with
the FULL gadget scaffolding copied from vendor's `on post-fs` block (mkdir /dev/usb-ffs, mkdir
/config/usb_gadget/g1, idVendor/bcdDevice/bcdUSB, strings/0x409, functions incl ffs.adb,
configs/b.1, MaxPower, os_desc symlink, mount functionfs) followed by the v2 property block.
That removes all dependence on vendor's post-fs having run. Still a 602 MB vendor write.

## 25h. HONEST STATUS
The device is in its best state of the project (BCB cleared, lk_crash gone, /data freshly formatted
by recovery, no forced recovery routing), but the boot still stalls silently on the logo and we
still have no console, no adb and no BCB reason for the post-wipe failure. Two instrumentation
attempts have failed. The BCB (25a) remains the only channel that has ever yielded a reason, and it
only records FAILURES, not HANGS.

## 25i. EARLY-ADB v3 (self-contained, `on early-fs`) — ALSO SILENT. THIS IS DECISIVE.
work/zzz-earlyadb-v3.rc (2760 B) removed EVERY dependency on vendor:
  - trigger `on early-fs` (configfs is mounted in `on init`, GSI init.rc line 226, so it exists)
  - builds the gadget itself using vendor's `on post-fs` block VERBATIM (lines 5-41 of
    /vendor/etc/init/hw/init.mt6771.usb.rc: /dev/usb-ffs, g1, idVendor/bcdDevice/bcdUSB,
    strings/0x409, all functions incl ffs.adb, configs/b.1, MaxPower, os_desc symlink,
    mount functionfs)
  - then applies vendor's full `on boot` property set (incl. vendor.usb.acm_cnt=0)
Placed in vendor: work/vendor_earlyadb3.img (inode 2785, 0644, root:root, 2760 B, content verified,
security.selinux = vendor_configs_file, e2fsck clean, size exact). Flashed cleanly.
RESULT: booted, logo, 7+ minutes, ZERO USB enumeration.

## 25j. *** CONCLUSION: SECOND-STAGE INIT IS NOT REACHING `on early-fs` ***
v3 depends on nothing but second-stage init running and configfs being mounted. Its silence,
together with v1 and v2, means the boot is failing in FIRST-STAGE init or at the handover to
second stage — NOT in the keymaster/TEE chain, and not anywhere an rc file can observe.
This is a HARD structural limit: first-stage init parses no .rc files, so rc-based
instrumentation cannot reach it by construction. Do not attempt a v4 rc.
NOTE the tension with 25b: a PRE-WIPE boot reached post-fs-data (BCB said init_user0_failed), so
first stage completed then. Post-wipe the behaviour changed (fail-fast -> silent hang) and the
evidence now points earlier. Either the wipe changed first-stage behaviour, or the pre/post-wipe
failures are different faults. UNRESOLVED — and worth treating as the central open question.

## 25k. WHAT IS LEFT (all heavy, none cheap)
  a. Bisect with `fastboot boot <img>` RAM boots — bypasses flash validation and lets images be
     tried without writing. Does not give visibility, but iterates fast.
  b. Build TWRP for this board (device trees exist, no prebuilt anywhere) for a real root shell.
     Multi-day.
  c. Patch LK like phhusson's fenrir/ezpad fix (21d) to force permissive + NOP auth checks.
  d. Accept the Baylibre finding (21d): RPMB corruption from repeated flashing breaks OP-TEE TA
     loading, fix requires rebuilding OP-TEE (CFG_REE_FS_ALLOW_RESET=y) which is not possible here.

