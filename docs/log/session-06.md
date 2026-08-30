# Log — session 6 (2026-08-25): TEE root cause + operational lessons

**Validity: HIGH — this is the most important historical section.** 18a (TEE/RPMB/keymaster chain)
and 18c (operational lessons that cost hours) are still the backbone of the project. 18g is
refuted by 22b. 18e step 1 is superseded by `docs/04-findings.md`.

---

# ============================================================================
# SECTION 18 — 2026-08-25. ROOT CAUSE FOUND. SECTIONS 15-17 ARE LARGELY WRONG.
# ============================================================================
READ THIS SECTION FIRST. It supersedes 15, 16 and 17 wherever they disagree.

## 18a. THE ROOT CAUSE (evidence-backed, reproduced twice)
The device does NOT hang. init deliberately reboots. Chain, verbatim from
backup/expdb_fresh4.bin @ byte 20094690 (read it: tail -c +20094691 <file> | head -c 612868 | strings):
    TKCore:tee_rpmb_key_gen:291: Using provisioned key
    TKCore:tee_rpmb_init:1242: Verify RPMB Key failed with 0x7      <- TEE secure storage broken
    TKCore:init_truststore:143: Setup rpmb fs failed with 0x7
    vold: keystore2 Keystore generateKey returned service specific error: -64
    cutils: Failed to mkdir(/data/misc/vold/user_keys): No such file or directory
    vdc: Command: cryptfs init_user0 Failed
    init: Entering shutdown mode
    init: Reboot start, reason: reboot,userrequested,recovery
=> The TrustKernel TEE's RPMB secure storage fails to initialise. keystore2 therefore cannot mint
   the FBE key, vold fails, and init REBOOTS TO RECOVERY. "Hangs on logo" and "drops to recovery"
   were always the SAME EVENT. LK's splash is never replaced because userspace dies in
   `on post-fs-data`, ~13 s in. /system, /vendor, /metadata AND /data all mount fine.
   zygote/system_server/SurfaceFlinger/bootanim: 0 hits in all 9 expdb captures.

## 18b. FBE-STRIP RESULT (the experiment that was never recorded) — IT WORKS, PARTIALLY
Wrote work/vendor_a_nofbe.img over the vendor region (mtk wo 0x111400000 0x25A15000), 2026-08-25 21:48.
New capture work/expdb9.bin (read 22:00). Compared with the old failure:
    cryptfs / init_user0 / encryptFstab / generateKey  -> 0 occurrences (was the failure)
    kernel_charging_boot                                -> 0 (a genuine Android boot, not KPOC)
    /data mounts, resize2fs runs on dm-2
=> Removing FBE ELIMINATES the vold/keystore failure entirely. Boot cycle went from ~13 s to ~5 min.
NEW failure, one layer deeper (work/expdb9_newest.txt, from offset 19105518):
    TKCore:tee_ta_rpc_load:1366: load TA failed with 0xffff0007
    TA <9ef77781-7bd5-4e39-965f20f6f211f46b> => Error: ffff0007      (repeats every 1 s)
    init: Could not find 'android.hardware.keymaster@4.0::IKeymasterDevice/default'
    wait_for_keymas: Waited one second for android.system.keystore2.IKeystoreService/default
=> Same underlying TEE fault, different victim: the TEE cannot LOAD the keymaster TA, so the
   keymaster HAL never registers, keystore2 never starts, and `wait_for_keymaster` blocks the boot
   until it gives up and reboots. THE TEE IS THE ROOT CAUSE, FBE was only its first symptom.
Facts about the TA: it IS present on the device — UUID string lives in /vendor/app/t6 (TrustKernel
TA store, inode 25). HAL is /vendor/bin/hw/android.hardware.keymaster@4.1-service.trustkernel.
Vendor also ships /vendor/lib64/libpuresoftkeymasterdevice.so (a SOFTWARE keymaster) — unexplored.

## 18c. OPERATIONAL LESSONS THAT COST HOURS — READ BEFORE TOUCHING THE DEVICE
1. *** NEVER HOLD POWER DURING A BROM WRITE. *** MTK's PMIC does a long-press shutdown at ~10-15 s.
   Every large write died at exactly 10-15 s: boot_a @15.8%, vendor @3.3%, vendor @8.0%, all with
   "Device disconnected". Small writes survived only because they finished inside that window.
   CORRECT BROM ENTRY: hold VolUp+VolDown ONLY (NO Power), plug USB while holding, release ~10 s.
   With that change the 602 MB vendor write ran start-to-finish (7% -> 39.5% -> 75.4% -> done).
   Corroboration: 'Long press shutdown' appears 100x in expdb_fresh4.bin and 589x in expdb8.bin.
2. *** THE UDEV RULE DIES ON EVERY LAPTOP REBOOT (/run is tmpfs). *** Symptom: the kernel enumerates
   0e8d:0003 fine and you can see it in /sys, but mtkclient prints "Handshake failed, retrying"
   forever because it cannot claim the interface as non-root. Check FIRST, every session:
     ls /run/udev/rules.d/99-mtk.rules
   Restore (needs the human, agent cannot sudo): see section 2 one-liner.
3. mtkclient must be FRESH. A successful run has ZERO handshake failures. Once it has retried and
   wedged it never recovers — kill it and start a new one, and only THEN do the button sequence.
   Correct order: device off+unplugged -> start mtk -> wait for it to be listening -> BROM entry.
4. PLUGGING USB INTO A POWERED-OFF TABLET BOOTS MEDIATEK CHARGING MODE (KPOC), NOT ANDROID.
   In KPOC init runs `on charger` only. To boot Android: cable OUT, press Power, then attach USB
   ~30 s after the logo appears. Check any capture with: grep -ac kernel_charging_boot <expdb>
5. 0e8d:20ff + one class-03 HID interface IS THE VENDOR'S KPOC CHARGER GADGET
   (firmware/vendor_a.img @19920018: "### HID for KPOC ###", idProduct 0x20FF, hid.gs0).
   It is NOT evidence about Android userspace. Every conclusion in 15/17 built on it is void.
6. expdb is NOT exhausted (15h was wrong). It is a ~3.0 MB ring starting at byte 17,842,178.
   Each boot appends ~70 KB; a kernel console is 0.6-1.5 MB. Reads do not disturb it (fresh6 and
   fresh7 are byte-identical). It went stale because REPEATED POWER CYCLES EVICTED THE RECORDS.
   The kernel console lives in the DRAM log store until the NEXT preloader+LK pass copies it into
   expdb, and BROM/DA retrains DRAM — so after a failed boot, LET IT REACH THE LOGO ONCE MORE
   before entering BROM, or the log is destroyed. One boot, one read.
7. *** THE BACKUPS ARE TRUNCATED. *** backup_all.sh's comma-list read pulled exactly 8,388,608
   bytes from each partition's START OFFSET regardless of length; small partitions over-ran into
   the next one (backup/para.bin bytes 0x80000+ are literally backup/expdb.bin bytes 0+).
   logs/backup_run.log prints correct sector counts, so the log looks fine while the files are wrong.
   TRUNCATED: nvram nvdata nvcfg metadata md1img_a/b otp gz_a/b flashinfo vbmeta_vendor_a/b
             protect2 boot_b vendor_boot_b expdb
   NEVER READ AT ALL: md_udc (the REAL /metadata), items, cam_vpu1/2/3_a+b, userdata
   COMPLETE AND TRUSTWORTHY: boot_a_full.bin, vendor_boot_a_verify.bin, super.bin, gpt.bin,
                             expdb_fresh*.bin
   DO NOT RESTORE ANY TRUNCATED FILE. Re-read per-partition (single-partition `mtk r <name> <file>`
   is proven full-length) or with `mtk ro <offset> <length> <file>`.
8. "Wrote X with sector count N" reports the PARTITION size, not the payload. It is not verification.

## 18d. RETIRED CLAIMS (do not act on these again)
- 17i SurfaceFlinger/HWC deadlock theory: REFUTED, death is ~13 s earlier in on post-fs-data.
- 16c missing-e2fsck theory: REFUTED, fs_mgr mounts anyway; work/vendor_boot_fsfix.img is pointless.
- 17j "20ff is a kernel gadget / userspace may die early": REFUTED, see 18c.5.
- 15b/15c/17i vendor usb.config + ro.debuggable patching: POINTLESS. adbd starts from `on boot`;
  the boot dies in `on post-fs-data`. No property can reach it. The GSI already sets all of them.
- 17h "blanking vbmeta_system helped": CONFOUNDED, that trial also reverted vendor and the 20ff it
  cited was a charging-mode boot. No information was obtained.
- 15f "metadata erased": WRONG PARTITION. /metadata is md_udc; the `metadata` partition is in no fstab.

## 18e. NEXT STEPS
1. The boot now blocks in wait_for_keymaster. Decide between:
   a. BYPASS the TEE: get Android to use a software keymaster, or stop it waiting. Vendor ships
      libpuresoftkeymasterdevice.so. Investigate whether the trustkernel HAL can be replaced or
      whether a GSI/property makes keystore2 tolerate a missing keymaster.
   b. REPAIR the TEE: find why RPMB verification fails (0x7) and the TA will not load (0xffff0007).
      The RPMB key is programmed once into the UFS RPMB LU (mtkclient reports LU1/LU2 = 0x400000).
      NO STOCK BASELINE EXISTS, so it is still unknown whether this is a regression from the
      owner's fastboot erase or how this tablet always behaved. Establishing that matters.
2. Re-read the truncated partitions at full length FIRST (18c.7) before judging any TEE partition.
   Especially: md_udc, nvdata, nvcfg, protect1, protect2, seccfg.
3. Keep using the phh lineage. TrebleDroid A14 and pure AOSP are worse (17e).

## 18f. WHY THE TEE FAILS — IT MAY NOT BE BROKEN, IT IS SELINUX-FENCED (2026-08-25 22:05)
work/expdb9_newest.txt contains 130 IDENTICAL denials, all naming the TrustKernel TA loader:
    avc: denied { read } for comm="tkuinit" name="u:object_r:default_prop:s0"
         dev="tmpfs" ino=9421 scontext=u:r:tee:s0 tcontext=u:object_r:default_prop:s0
`tkuinit` is TrustKernel's userspace TA loader running as u:r:tee:s0. The GSI's sepolicy does not
grant it read on default_prop, so it is blocked 130 times (once per 1 s retry) — which is exactly
why tee_ta_rpc_load returns 0xffff0007 "item not found" even though the TA file IS present
(/vendor/app/t6, inode 25; HAL = /vendor/bin/hw/android.hardware.keymaster@4.1-service.trustkernel).
=> STRONG HYPOTHESIS: the TEE is not damaged; the GSI's sepolicy fences off the vendor TA loader.
   If so, the RPMB failure in 18a is a downstream symptom, not the root cause, and SELinux
   permissive should fix the whole chain.
Other denials seen (all benign/expected): phhsu_daemon (resize2fs, mount, cp, dmesg),
hal_bootctl_default + aee_aedv reading an unlabeled fstab.mt8788 on dm-1.
Full denial census: 132 read, 2 ioctl, 2 getattr, 1 sys_rawio, 1 syslog_console, 1 fsetid.

## 18g. *** MTK LK REJECTS androidboot.selinux=permissive IN THE KERNEL CMDLINE *** (reproduced 2x)
Any boot image whose cmdline is "bootopt=64S3,32N2,64N2 buildvariant=user androidboot.selinux=permissive"
goes black at ~13 s and lands in BOOTLOADER FASTBOOT (0e8d:201c, is-userspace: no) instead of booting.
  - work/bootmod/boot_permissive.img  -> fastboot (Aug 24)
  - work/bootmod/boot_keys_perm.img   -> fastboot (Aug 25 22:08)
The byte-identical image WITHOUT the permissive suffix (work/bootmod/boot_goodkeys.img) normal-boots
fine, so it is the CMDLINE, not the ramdisk. (Old section 15g was right in substance but blamed the
ramdisk; the ramdisk is fine — rebuilt ramdisks normal-boot.)
WORKAROUND, BUILT AND VERIFIED: deliver the flag via BOOTCONFIG instead. vendor_boot is header v4
and has a bootconfig section that LK never parses; Android 12 init reads androidboot.* from
/proc/bootconfig as well as the cmdline.
    printf 'androidboot.selinux=permissive\n' > work/bootcfg.txt
    mkbootimg --header_version 4 --vendor_boot work/vendor_boot_permcfg.img \
      --vendor_ramdisk work/vbe/vendor_ramdisk00 --dtb work/vbe/dtb --vendor_cmdline "" \
      --board tb8788p1 --vendor_bootconfig work/bootcfg.txt \
      --base 0 --kernel_offset 0x10008000 --ramdisk_offset 0x11000000 --tags_offset 0x10000100 \
      --dtb_offset 0x11f00000 --pagesize 4096
=> work/vendor_boot_permcfg.img (2281472 B) EXISTS AND IS VERIFIED
   (unpack_bootimg reports "vendor bootconfig size: 31", content androidboot.selinux=permissive).
   Built from work/vendor_boot_e2fsck.img's own ramdisk+dtb, so nothing else changes.
   NOT YET FLASHED — blocked by 18h.

## 18h. *** LK REFUSES TO FLASH ON LOW BATTERY *** (2026-08-25 22:12)
    Sending 'vendor_boot_a' (2228 KB)  FAILED (remote: 'low power, need battery charging.')
LK has a battery threshold for fastboot flash. This is a definitive LK message, not a guess, and it
means "the tablet is at >50%" readings are not reliable. It probably also explains the repeated
KPOC charging-mode boots. CHARGE ON A WALL CHARGER, POWERED OFF (KPOC charging is the fast path and
is what you want for charging, even though it is useless for testing).
LK exposes real numbers — use them instead of guessing:
    fastboot getvar battery-voltage ; fastboot getvar battery-soc-ok
State when this happened: boot_a flash SUCCEEDED (now = boot_goodkeys.img, LK-acceptable),
vendor_boot flash FAILED so vendor_boot is still work/vendor_boot_e2fsck.img (no bootconfig yet).

## 18i. IMMEDIATE NEXT STEPS (everything is built; only battery blocks)
1. Charge, then confirm with `fastboot getvar battery-voltage` / `battery-soc-ok`.
2. fastboot flash vendor_boot work/vendor_boot_permcfg.img
3. Boot: cable OUT -> press Power -> plug USB ~30 s after the logo -> hands off 3 min.
4. Expect, if 18f is right: tkuinit reads props -> TA loads -> keymaster HAL registers ->
   keystore2 starts -> boot proceeds past wait_for_keymaster into zygote/SurfaceFlinger.
   The GSI already sets ro.debuggable=1 and persist.sys.usb.config=adb, so adb should appear.
5. If it still fails, read expdb (18c.6 rules: let it reach the logo ONCE more first, then BROM,
   volume keys ONLY) and diff against work/expdb9_newest.txt.
6. If permissive fixes it, the long-term fix is a sepolicy patch granting u:r:tee:s0 read on
   default_prop rather than running permanently permissive.

## 18j. PERMISSIVE-BOOTCONFIG TEST: INCONCLUSIVE — BATTERY IS THE BLOCKER (2026-08-25 23:15)
Flashed work/vendor_boot_permcfg.img successfully (LK accepted it once battery-soc-ok went yes).
Booted 22:56. Sat on the logo 10+ MINUTES WITHOUT REBOOTING — the enforcing FBE-stripped run gave
up and rebooted at ~5 min, so behaviour did change. No USB gadget ever appeared.
Capture work/expdb10.bin (read 23:12, preloader window — BROM entry was not cooperating; the plain
preloader dance works fine for reads and is easier).
WHAT THE CAPTURE SHOWS:
 - `androidboot.selinux=permissive` IS in the kernel cmdline LK passes (offsets 19677555, 19685361),
   alongside androidboot.force_normal_boot=1 and verifiedbootstate=orange. So permissive IS being
   delivered to the kernel. (Note: it appears in the CMDLINE, so LK propagates the vendor_boot
   bootconfig into the cmdline rather than keeping it separate.)
 - Newest record: `mt_charger_probe KPOC(0)` (a real boot, not charging mode) then
   `init: init first stage started!` — and then nothing. No second stage in the captured window.
 - *** [pl_check_bat_protect_status]: check VBAT=3479 mV ... stop charging... ***
   The battery is at 3.479 V. Li-ion cutoff is ~3.3 V. LK had reported 3773 mV in fastboot minutes
   earlier, so it SAGS HARD under boot load.
 - kernel_charging_boot = 3 in this capture: the power-cycling needed to save the log itself filled
   the ring with KPOC boots and evicted/truncated the Android console we wanted.
CONCLUSION: the test is INCONCLUSIVE, not failed. The device cannot hold a boot long enough at this
charge level, and the evidence channel (expdb ring) is being destroyed by the power cycles required
to use it. tkuinit/load-TA-failed markers in expdb10 are at ~19.20MB = the OLD enforcing record,
partially overwritten — NOT new data.

## 18k. THE CATCH-22 TO PLAN AROUND
This tablet only charges properly in MediaTek KPOC mode (powered OFF, cable in). It has never
booted Android, so Android's charging management has never run. Every test interrupts the only
charging path it has. At 3.4-3.7 V: LK refuses to flash ("low power, need battery charging"),
boots brown out, and it keeps falling back into charging mode.
BEFORE THE NEXT SESSION: leave it on a WALL CHARGER, POWERED OFF, UNDISTURBED, FOR SEVERAL HOURS.
Verify with LK's own numbers before doing anything else:
    fastboot getvar battery-voltage     # want comfortably >3.9V, ideally >4.0V
    fastboot getvar battery-soc-ok
Do NOT trust the on-screen/percentage impression; it has been wrong all project.
Budget the power cycles too: each one costs ~70KB of a 3MB expdb ring, and a kernel console is
0.6-1.5MB. Plan one boot, one read.

## 18l. STATE AT END OF SESSION 6
  boot_a        = work/bootmod/boot_goodkeys.img   (adb_keys, stock fstabs, NO permissive cmdline)
  vendor_boot_a = work/vendor_boot_permcfg.img     (e2fsck ramdisk + bootconfig permissive)
  vendor        = work/vendor_a_nofbe.img          (stock vendor, FBE STRIPPED from fstab)
  system_a      = phh A12 GSI (gsi_a12_arm64ab.img, flashed via fastbootd)
  vbmeta_system_a = blank Flags:3
  para          = normal boot
  Boot result: sits on logo 10+ min, no reboot, no USB gadget. Battery 3.479V under load.

