# Log — sessions 4-5 (2026-08-23 to 08-24): fastboot/fastbootd discovery

**Validity: LARGELY WRONG.** Section 18 opens by stating that 15-17 are largely wrong, and 18c.5
voids every conclusion built on the `0e8d:20ff` USB ID (it is the vendor KPOC charger gadget, not
evidence about Android userspace). The durable finds here: fastboot and fastbootd are reachable,
and the MTK text boot menu navigation. Both are in `docs/01-access.md`.

---

## 14. SESSION 4+5 ADDENDUM (Aug 23 21:45 -> Aug 24 19:10)
READ THIS AFTER SECTION 0 — it SUPERSEDES parts of sections 0, 11 and 13.

### 14a. What section 0 now gets wrong
- "system_a contains TrebleDroid ci-20250415 A14" is SUPERSEDED. A rebuilt `custom_super.bin`
  was written over the whole super partition on Aug 24 00:15 (item 7 below).
- "NO USB enumeration at all" is SUPERSEDED. The half-booted device DOES enumerate and DOES
  set a product string from GSI props (item 9 below).
- Section 0 "NEXT STEP" items 1-3 are all done or superseded; use section 14e instead.

### 14b. Session 4 work (all verified)
1. 21:45 boot_adb2 built. work/cmp_orig vs work/cmp_new (unpacked stock boot_a vs modified):
   kernel IDENTICAL (15025721 B), dtb IDENTICAL (119773 B), ramdisk differs
   (11512070 -> 11458844 B). Confirms only the ramdisk was touched.
2. 21:50 `para` RESTORED from backup (fix_para.sh) to clear the stuck boot-to-recovery flag:
   "Wrote backup/para.bin to sector 264 with sector count 128", rc=0.
3. 22:08-23:27 expdb re-read 5 more times (logs/expdb_read3..7.log, work/expdb*_*.txt).
   The console ring kept wrapping. Latest capture work/expdb7_console.txt (1.2 MB) contains
   ONLY the LK stage - no kernel/init console. NO new hang evidence was obtained.
   => expdb is exhausted as a diagnostic. Stop re-reading it.
4. 22:10 FBE STRIPPED from fstab -> work/fstabfix/fstab.mt6771 and fstab.mt8788
   (.orig kept next to each). Exact change, /data line only:
     - mount opts: dropped `inlinecrypt`
     - fs_mgr flags: dropped `fileencryption=aes-256-xts:aes-256-cts:v2`
       and `keydirectory=/metadata/vold/metadata_encryption`
5. 22:11 work/vendor_a_nofbe.img = stock vendor ext4 with the patched fstabs.
   631328768 B = EXACTLY vendor_a's 1233064 sectors, so it drops into super unchanged in size.
6. 22:22 work/vendor_boot_nofbe.img (1409024 B, VNDRBOOT magic) = vendor_boot rebuilt with the
   patched fstabs inside work/vendor_ramdisk2.cpio.gz. This is the one that matters: first-stage
   init reads its fstab from the VENDOR_BOOT ramdisk, not from vendor.
7. 23:51 work/custom_super.bin (6442450944 B) built. lpdump shows layout IDENTICAL to stock:
   metadata v10.2, virtual_ab_device, 3 metadata slots, system_a 6564384 sect @2048,
   system_b 190920 @6795264, vendor_a 1233064 @6987776.
   VERIFIED this session: the vendor_a region inside custom_super.bin is byte-identical to
   vendor_a_nofbe.img (first 8 MB cmp = MATCH) -> the FBE-stripped vendor IS baked in.
8. Aug 24 00:15 SUPER WRITTEN, rc=0:
   "Wrote work/custom_super.bin to sector 245760 with sector count 1572864" (logs/super_write.log).

### 14c. Session 5 findings (Aug 24)
9. NEW EVIDENCE - the half-boot state is NOT silent. With the tablet plugged in and hung:
     0e8d:20ff  product "Phh-Treble Go"  manufacturer "unknown"  serial P11WAMZ230800161
     exactly ONE interface: 7-1:1.0 class=03 (HID), driver usbhid.  No adb. No fastboot.
   Two conclusions:
     a) Userspace reaches USB gadget configuration and sets the product string from the GSI's
        own props => init/second-stage is alive much later than section 11a assumed.
        The gadget is configured HID-only, so adbd simply is not in that composition.
     b) system_a currently holds a phh Treble **Go** GSI (came in via custom_super.bin),
        NOT TrebleDroid A14.
10. udev rule gotcha COST 13 MINUTES: /run/udev/rules.d/99-mtk.rules had been wiped by a laptop
    reboot. Symptom is an endless "Handshake failed, retrying..." even though the kernel
    enumerates 0e8d:2000 fine. Rule restored 19:05. See section 2 for the one-liner. CHECK THIS
    FIRST whenever handshake fails.
11. 19:09:33 WRITE rc=0 - flash_nofbe.sh, both partitions in ONE DA session:
      boot_a        <- work/bootmod/boot_adb2.img       (0x1960800 = 26609664 B) sector 122112
      vendor_boot_a <- work/vendor_boot_nofbe.img       (0x158000  = 1409024 B)  sector 138496
    Read-back verification: see logs/nofbe_verify.log + work/verify_nofbe/.

### 14d. Where the boot theory now stands
The device now has, simultaneously and for the first time:
  - FBE stripped from the first-stage fstab (vendor_boot_a) AND from vendor inside super
  - adb-enabling props in the boot_a ramdisk default.prop
So the next normal boot is a clean two-way test:
  - adb appears  => FBE key setup on the erased userdata/metadata WAS the hang. Get logcat.
  - identical hang => FBE is NOT the cause. Then the HID-only gadget from item 9 becomes the
    strongest lead: userspace is alive but the composition/adbd or the display/HWC path is stuck.

### 14e. NEXT STEPS (replaces section 0 "NEXT STEP" and section 13 items 0-1)
1. Verify the 19:09 write via read-back cmp (script already does this on the 2nd power dance).
2. Boot normally WITH USB attached. Poll `adb devices` for ~5 min.
   - adb up => `adb shell` should be root (ro.debuggable=1). Grab: logcat -b all, dmesg,
     getprop, ls -l /data, and `getprop sys.usb.config` / `getprop sys.usb.state`.
   - still HID-only => read `sys.usb.*` is impossible without adb, so go to step 3.
3. If still no adb: `fastboot reboot fastboot` sanity check, then try AndyYan LineageOS
   arm64_ab GSI (best MTK tablet track record) via fastbootd.
4. Slot-B insurance still NOT done: copy A-slot images into B so LK cannot fall to blank B.

## 15. SESSION 5 (Aug 24, 19:00-21:10) — MAJOR ACCESS BREAKTHROUGH
This section supersedes section 14e. Read 14 first, then this.

### 15a. THE BIG WIN: no more power dances
`fastboot` and `fastbootd` are BOTH reliably reachable, and adb in recovery is AUTHORIZED.
Flashing boot_a now takes ~1 second instead of a dance + mtkclient session.
  - bootloader fastboot: 0e8d:201c "Android"   (is-userspace: no)
  - fastbootd:           18d1:4ee0 "P12W"      (is-userspace: yes)
  - recovery + adb:      18d1:d001 "P12W"      (adb state "recovery", AUTHORIZED)
Route in: force-off -> VolUp+Power -> MTK text menu -> Fastboot Mode.
ONCE THERE you can drive everything remotely, no buttons:
    fastboot reboot bootloader | fastboot reboot fastboot | fastboot reboot recovery
    adb reboot bootloader   (works from recovery)
The udev rule already covers 0e8d; 18d1 worked without extra rules on this machine.

### 15b. ROOT CAUSE of "no adb ever" — FOUND
Stock vendor sets `persist.sys.usb.config=none` in ALL FOUR of its prop files:
  /build.prop (line 270), /odm/etc/build.prop, /odm_dlkm/etc/build.prop, /vendor_dlkm/etc/build.prop
Second-stage init composes the USB gadget from that -> empty gadget -> the 0e8d:20ff HID-only
enumeration we kept seeing. The props flipped in boot_a's ramdisk default.prop are FIRST-STAGE /
RECOVERY only and never affected adbd.
CONFIRMED the vendor props are live and DO control the gadget (see 15c).

### 15c. Patching that prop made things WORSE — and why that is informative
Patched all four to `persist.sys.usb.config=adb` (byte-preserving in-place edit, so mode/owner/
SELinux xattr/size all untouched; e2fsck clean; read-back from flash byte-identical).
RESULT: device then enumerated NOTHING AT ALL (previously 0e8d:20ff).
MECHANISM: with config=adb, init builds an FFS-based adb gadget and waits on `sys.usb.ffs.ready`
before writing the UDC. adbd is what sets that flag. adbd never starts -> UDC never written ->
zero enumeration. So: the vendor prop IS read, and adbd is NOT running in the GSI.
=> reverted to pristine stock vendor (firmware/vendor_a.img) via fastbootd.

### 15d. adb AUTHORIZATION in recovery — SOLVED
`ro.adb.secure=0` in the ramdisk did NOT authorize adb. What works: put the host's adb PUBLIC key
in the ramdisk root as `/adb_keys` (mode 0644 root:root).
  adb pubkey ~/.android/adbkey > work/adbkey.pub    (host had adbkey but no .pub)
  cp work/adbkey.pub work/bootmod/rd/adb_keys
Result: `adb devices` -> "P11WAMZ230800161  recovery" (NOT unauthorized).
ALSO: with ro.debuggable=1 the stock recovery menu grows a lot of extra entries (apply update
from adb, mount /system, view recovery logs, graphics/locale test, enter fastboot, power off)
— proof the boot_a ramdisk prop edits ARE live in recovery.

### 15e. recovery `adb shell` is BROKEN (do not sink time into it)
Every shell spawn dies:
  adbd F shell_service.cpp:380] Could not set SELinux context for subprocess
  libc: Fatal signal 6 (SIGABRT) in adbd
Tried and did NOT fix it: ro.debuggable=0 + ro.secure=1 (stock values). Same crash.
Likely cause: a plain cpio repack cannot carry the ramdisk's security.selinux xattrs, so the
domain transition adbd needs is unavailable. WHAT DOES WORK: the adb SYNC service.
  `adb ls <dir>` and `adb pull <file>` work fine (no subprocess).
  /proc is listable. /sys, /cache, /tmp, /metadata list EMPTY (not mounted in recovery).
  /proc/last_kmsg does NOT exist (this kernel uses pstore, which needs a shell to mount).

### 15f. fastbootd can do things LK cannot
  fastboot erase userdata   -> OKAY [1.106s]   (LK's `-w` fake-completes in 3s; this is real)
  fastboot erase metadata   -> OKAY
  fastboot flash vendor <img> -> works (sparse, 3 chunks, ~26s) — logical partitions OK
  fastboot format:ext4 ...  -> FAILS "Fastboot HAL not found"
  fastboot -w               -> FAILS "wipe task partition not found: userdata/cache/metadata"
DONE THIS SESSION: pristine stock vendor reflashed; metadata + userdata erased for real.

### 15g. LK REJECTS my rebuilt boot images for NORMAL boot (but not for recovery)
Rebuilt boot images (work/bootmod/boot_adbkeys.img, boot_adbkeys2.img, boot_permissive.img)
all boot FINE via `fastboot reboot recovery`, but on a normal `fastboot reboot` LK bounces
straight back into fastboot (0e8d:201c) instead of booting. work/bootmod/boot_adb.img
(session 3's build) normal-boots correctly.
=> The `androidboot.selinux=permissive` experiment NEVER ACTUALLY RAN. Untested, still worth doing,
   but it must be built the way session 3 built boot_adb.img, not with my mkbootimg args:
   mkbootimg --base 0 --kernel_offset 0x40080000 --ramdisk_offset 0x55000000 --tags_offset 0x54000000
     --dtb_offset 0x54000000 --pagesize 2048 --os_version 12.0.0 --os_patch_level 2023-07
     --header_version 2   (kernel+dtb verified byte-identical; only the cmdline/ramdisk differ)
   Suspect MTK LK's fixed cmdline buffer or an offset/header nuance. INVESTIGATE BEFORE REUSING.

### 15h. expdb is DEAD as a diagnostic — stop reading it
expdb8 (Aug 24 20:25, 20MB) contains NO recent boot at all. The only Android console in it is a
fastbootd session from Aug 23 20:52 plus one `Linux version 4.19.191 ... Aug 18 2023`.
No "first stage", no vold, no SELinux, nothing. expdb only flushes its console ring on clean
shutdown paths; a hung boot that you force-power-off never writes it. Every future read will be stale.

### 15i. Device state at end of session 5
  boot_a        = work/bootmod/boot_adb.img (session 3 build; normal-boots; NO /adb_keys)
  vendor_boot_a = work/vendor_boot_rebuilt.img (session 3 build, stock fstab, FBE intact)
  vendor_a      = firmware/vendor_a.img  PRISTINE STOCK (FBE intact, usb.config=none)
  system_a      = phh Treble "Go" GSI (came in via session 4's hand-built custom_super.bin)
  metadata, userdata = ERASED for real via fastbootd
  slot metadata: slot-successful:a=yes, slot-unbootable:a=no, slot-retry-count:a=7
  Normal boot: goes quiet after preloader, no USB enumeration.

### 15j. NEXT STEPS (supersedes 14e)
1. Get to fastboot (VolUp+Power menu). From there everything is remote — never dance again.
2. Rebuild the permissive boot image so LK accepts it for NORMAL boot (see 15g), then test
   `androidboot.selinux=permissive`. SELinux denials against MT8183 vendor HALs are the classic
   cause of a GSI that reaches second-stage init and then wedges with LK's splash still on screen
   (SurfaceFlinger never takes over the display — which is exactly what "static Cwowdefu logo" means).
3. Combine with /adb_keys in the SAME image so that if it boots, adb is immediately authorized.
4. If still hanging, flash a NON-TrebleDroid-based GSI. Both failures so far (phh A12, TrebleDroid
   A14) share a lineage; LineageOS 21 on SourceForge is ALSO TrebleDroid-based
   (path lineage-21-pre-qpr2-td) so it is a weak experiment. Consider instead:
     sourceforge.net/projects/andyyan-gsi/files/aosp-pure-userdebug/
       CP2A.260605.016-gsi_arm64-cp2a-userdebug.img.gz   <- pure AOSP, USERDEBUG (adb root by default)
   Flash via fastbootd: `fastboot flash system <img>`.
5. Remaining unknown: whether /data ever mounts. Only a working shell answers it.

### 15k. END OF SESSION 5 — battery + staged next steps
At ~21:05 the tablet stopped enumerating on USB entirely. At ~21:25 selecting Fastboot Mode made
the screen go BLACK with no enumeration. Leading explanation: FLAT BATTERY. The tablet spent hours
hanging at the LK splash and being force-power-cycled, which never reaches Android power management,
so it never charged. LK's fastboot mode powers up the display + USB PHY (a current spike) — a
browned-out battery dies exactly there. NOT caused by any flash: lk_a was never written, and
fastboot IS lk, so reaching fastboot at 21:04 proves lk is intact. `off-mode-charge=1` is set, so
off-mode charging works — use a WALL charger, not a laptop port.
If it still will not enumerate after charging, suspect the CABLE first (a charge-only cable powers
the tablet and shows Fastboot Mode on screen while never enumerating), then the laptop USB port
(the tablet lived on bus 7-1 all session). NOTE: `dmesg` is not readable without root on this
machine, so USB errors cannot be inspected.

STAGED AND READY TO FLASH (both already built and verified):
- work/bootmod/boot_perm2.img  (26609664 B)
    THE clean single-variable SELinux-permissive test. Built from the EXACT kernel/ramdisk/dtb
    bytes of boot_adb.img; `cmp -l` vs boot_adb.img shows the ONLY differing bytes are 105-135,
    i.e. the 31 chars of " androidboot.selinux=permissive" in the cmdline field. Header id hash
    unchanged (mkbootimg's id does not cover cmdline). Same file size.
    => If this NORMAL-boots, the cmdline is fine and 15g's problem was my repacked ramdisk.
       If it bounces to fastboot, MTK LK cannot take the longer cmdline. Either result is decisive.
- firmware/gsi_aosp_userdebug.img.gz
    sourceforge.net/projects/andyyan-gsi/files/aosp-pure-userdebug/
      CP2A.260605.016-gsi_arm64-cp2a-userdebug.img.gz
    Pure AOSP (NOT TrebleDroid/phh — both prior failures share that lineage) and USERDEBUG, so
    ro.debuggable=1 and adb root are built in. That sidesteps the whole 15b/15c usb.config problem:
    a userdebug GSI starts adbd itself. Flash via fastbootd: `fastboot flash system <img>` (gunzip first).

## 16. FIRMWARE SEARCH RESULT + LIKELY ROOT CAUSE FOUND (session 5, ~21:45)
Section 12 said the twin-ROM hunt found "nothing downloadable". THAT IS NOW WRONG.

### 16a. Twin firmware DOES exist and is downloadable
r0rt1z2-dumpyard/chuwi_hipadplus_dump  (GitHub, ~1.4GB)
  branch/description: full_tb8788p1_64_wifi-user 11 RP1A.200720.011 1632966161 release-keys
  = FULL stock dump of OUR BOARD (tb8788p1_64_wifi), Chuwi HiPad Plus, Android 11.
  Contains raw boot.img + dtbo.img and fully extracted system/ vendor/ product/ trees,
  plus boot/ramdisk/... (the unpacked first-stage ramdisk).
  CAVEAT: it is Android 11 / API 30; ours is Android 12 / API 31, so its `system` cannot pair
  with our A12 vendor (Treble needs system >= vendor), and its boot.img dtb targets Chuwi's panel,
  not ours (ours is er88577_wjwx101117c_wxga_boe per the LK log). NOT a drop-in ROM — but it is a
  perfect REFERENCE for what a correct boot chain on this board contains. That is how 16c was found.
Device trees for our EXACT board (tb8788p1_64_wifi_k419):
  hxxzqlh/twrp_device_ZYB_ZPD1202   (created 2026-08-10, has proprietary-files.txt => author had a dump)
  pola125/android_device_zyb_tb8788p1_64_wifi_k419   (same tree, ZYB ZPD1202)
  Both: prebuilt/kernel + prebuilt/dtb.img only. NO recovery/vendor_boot image, NO prebuilt TWRP.
Other tb8788p1 trees exist (readboy/alps/bsp variants, ycly2333, Tonyha7, Jorfei8, dhzdy...).
NO prebuilt TWRP image for this board was found anywhere. NO Cwowdefu P12W or ZYB ZPD1202 stock
ROM is downloadable (web search confirms section 12 on that point).

### 16b. BoardConfig.mk CONFIRMS our boot image parameters are correct
From pola125/…/BoardConfig.mk (our exact board):
  BOARD_KERNEL_BASE     := 0x40078000
  BOARD_RAMDISK_OFFSET  := 0x14f88000     -> ramdisk load 0x55000000
  BOARD_KERNEL_TAGS_OFFSET := 0x13f88000  -> tags load    0x54000000
  BOARD_KERNEL_PAGESIZE := 2048
  BOARD_KERNEL_CMDLINE  := bootopt=64S3,32N2,64N2 buildvariant=user
  BOARD_BOOTIMG_HEADER_VERSION := 2 ; BOARD_USES_RECOVERY_AS_BOOT := true
  BOARD_AVB_ENABLE := true ; BOARD_AVB_MAKE_VBMETA_IMAGE_ARGS += --flags 3
These match our rebuilt images EXACTLY (kernel load 0x40080000 = base+0x8000). So section 15g's
"LK rejects my header" guess was WRONG — the header is right. If LK still bounces a rebuilt image
on normal boot, the cause is the repacked RAMDISK, not the header.

### 16c. *** LIKELY ROOT CAUSE OF THE BOOT HANG ***
Our stock fstab (in vendor_boot ramdisk AND /vendor/etc) mounts system as:
  system /system ext4 ro wait,slotselect,avb=vbmeta_system,logical,first_stage_mount,\
      avb_keys=/avb/q-gsi.avbpubkey:/avb/r-gsi.avbpubkey:/avb/s-gsi.avbpubkey
and marks /metadata and /data with the `check` flag (fs_mgr runs e2fsck before mounting),
with /data also `formattable` (and userdata was ERASED, so first boot MUST check+format it).

STOCK first-stage ramdisk for this board (per the Chuwi dump) contains:
  first_stage_ramdisk/avb/q-gsi.avbpubkey
  first_stage_ramdisk/avb/r-gsi.avbpubkey
  first_stage_ramdisk/avb/s-gsi.avbpubkey
  first_stage_ramdisk/system/bin/e2fsck
OUR combined first-stage root contains NEITHER:
  - boot ramdisk        -> only first_stage_ramdisk/system/bin/snapuserd
  - vendor_boot ramdisk -> only fstabs + lib/modules   (20 entries, rebuilt from scratch in session 3
                           because vendor_boot_a had been ERASED to all zeros)
So: no e2fsck => the `check` on /data cannot run and the erased /data cannot be checked/formatted
=> /data never mounts => vold blocks => boot hangs. That is EXACTLY what the one good expdb capture
showed: progress THROUGH vold and then nothing. (The "sdc5/6/9/10 mounted" lines in that log are
protect1/protect2/nvdata/nvcfg — the /mnt/vendor/* mounts — NOT /data.)
And no avb/*.avbpubkey => the GSI-specific AVB verification path for /system has no keys.
This is the first explanation that fits ALL the evidence, and it is specific to a hand-rebuilt
vendor_boot — which is why no GSI ever booted no matter which one was flashed.

### 16d. THE FIX — BUILT AND READY: work/vendor_boot_fsfix.img (2285568 B)
Rebuilt from work/vendor_boot_rebuilt.img's own components, adding at BOTH / and
/first_stage_ramdisk/ (mirroring how session 3 placed the fstabs):
    avb/{q,r,s}-gsi.avbpubkey   (1032 B each, valid 4096-bit AVB pubkey blobs)
    system/bin/e2fsck           (837136 B, STATIC AArch64 ELF, e_machine 0xb7)
both taken from the Chuwi same-board dump. fstabs left STOCK (4013 B, FBE intact).
Verified: header v4, product name tb8788p1, ramdisk load 0x11000000, tags 0x10000100,
dtb 0x11f00000 — all identical to the image it replaces.
FLASH IT FIRST, before any GSI swap:
    fastboot flash vendor_boot work/vendor_boot_fsfix.img && fastboot reboot

## 17. SESSION 5 LATE (22:00-23:10) — operational wins + what is left
### 17a. *** BROM IS THE BULLETPROOF ENTRY PATH — USE IT WHEN ANYTHING GOES WRONG ***
When boot_a got half-written (interrupted flash), the device bootlooped and the preloader window
was only ~3s per ~19s cycle — far too short for a DA upload. BROM solved it instantly and twice:
  unplug -> hold Power 20-30s -> hold VolUp+VolDown+Power ALL THREE -> plug USB while holding
  -> keep holding 15-20s.   Result: 0e8d:0003, "BROM mode detected. Bypassing security."
BROM never boots anything, so a bootloop/corrupt boot_a cannot interfere. Also add --skipwdt to
the mtk command (MTK watchdog was resetting the device mid-DA-upload).
DO NOT PANIC over a bad boot_a flash again — BROM always gets it back.

### 17b. Force recovery deterministically via `para` (BCB)
This device has NO misc partition; the bootloader control block lives in `para` (0x80000 = 512KB).
Writing the string "boot-recovery" into the first 32 bytes (BCB command[32]) makes LK boot straight
to recovery instead of hanging on the logo:
    head -c 524288 backup/para.bin > work/para_recovery.bin
    printf 'boot-recovery\0...' | dd of=work/para_recovery.bin bs=1 seek=0 conv=notrunc
    mtk w para work/para_recovery.bin
VERIFIED WORKING. Remember to restore backup/para.bin (first 524288 B) to boot normally again.
NOTE: para is CURRENTLY SET TO boot-recovery. Restore it before expecting a normal boot.

### 17c. recovery `adb shell` is broken — permissive does NOT fix it
Flashed boot with androidboot.selinux=permissive + /adb_keys: adb authorizes fine, but every
shell spawn still dies with shell_service.cpp:380 "Could not set SELinux context for subprocess"
-> SIGABRT. So it is NOT about enforcing mode. Tried and failed: ro.debuggable=0/ro.secure=1,
permissive cmdline. A pristine-ramdisk variant was built (see 17d) but the device did not come
back before the session paused, so that test is STILL UNRESOLVED.
What DOES work in recovery: the adb SYNC service (`adb ls`, `adb pull`) and `adb reboot`.

### 17d. Pristine-ramdisk + concatenated adb_keys (built, test unresolved)
work/bootmod/boot_pristine_keys.img (26662912 B) — kernel/dtb/ramdisk taken from the ORIGINAL
stock boot (work/boot_a/{kernel,dtb,ramdisk}); adb_keys added by CONCATENATING a second tiny
gzipped cpio onto the untouched ramdisk (kernel initramfs supports concatenated archives), so the
original 11512070 ramdisk bytes are byte-identical (verified with cmp). This isolates whether the
broken recovery shell is caused by cpio repacking losing security.selinux xattrs, or is simply how
this OEM recovery is. IT WAS FLASHED but the device did not re-enumerate before the session paused.
RE-TEST THIS FIRST — it is a one-command answer.

### 17e. GSI attempt matrix (all now flashed via fastbootd, the clean path)
  phh A12 (gsi_a12_arm64ab.img)     -> hangs on logo. Got FURTHEST: reached USB gadget config.
  phh "Go" (via custom_super)       -> hangs on logo, enumerated 0e8d:20ff "Phh-Treble Go".
  TrebleDroid A14 (gsi_td_arm64ab)  -> drops to stock recovery (fails earlier than phh).
  AOSP pure userdebug (CP2A.260605) -> BOOTLOOPS, ~19s cycle, never reaches userspace USB.
                                       Pure AOSP lacks the MTK patches phh/TD carry. Worse. 
=> phh lineage is the one to keep using. Others are strictly worse on this hardware.
NOTE: with vendor usb.config=adb a hang gives ZERO enumeration, so it is LESS informative than
usb.config=none (which at least yields 0e8d:20ff proving second-stage init ran). Use =none when
you want to know how far it got; =adb only helps if adbd actually runs.

### 17f. XDA thread 4762602 — DEAD END, do not re-read
"Bricked Boss's Mediatek MT8183 chinese tablet with ab partition": single post, NO REPLIES, no
solution. That user's board is tb8788p1_64_**bsp**_k419 (Android 13, HAS init_boot) — a different
variant from our _wifi_ A12 layout, so their GPT is not ours. They also tried Blackview Tab 11 WiFi
and Chuwi HiPad Plus ROMs: both failed. Independent confirmation that same-SoC-other-tablet ROMs
do not work, and that stock for these tb8788p1 tablets is genuinely unobtainable.

### 17g. *** BEST UNTRIED LEAD: stale vbmeta_system ***
AVB flags currently on device (verified with avbtool on our backups):
    vbmeta_a         Flags: 3   (hashtree disabled + verification disabled)  <- fine
    vbmeta_system_a  Flags: 2   (verification disabled, HASHTREE STILL ENABLED)
    vbmeta_vendor_a  Flags: 2   (same)
vbmeta_system_a still carries the hashtree descriptor for the STOCK system that no longer exists —
system_a is now a GSI. Leaving a stale vbmeta_system behind when flashing a GSI is the classic
cause of exactly this failure, and blanking/erasing it is the standard fix. NEVER TRIED HERE.
Do it from fastboot (we already have blank images from session 1):
    fastboot --disable-verity --disable-verification flash vbmeta_system firmware/vbmeta_disabled.img
    (or simply: fastboot erase vbmeta_system)
Then boot phh A12. This is the single highest-value untried action.

### 17h. RESULT of the vbmeta_system fix (23:15) — partial progress, wall unchanged
Wrote via BROM in one session: boot_a=boot_goodkeys.img, vbmeta_system_a=blank Flags:3
(mtkclient padded it to 2048 sectors = 8MB, so the stale stock hashtree descriptor is fully wiped),
para=normal. Booted phh A12.
RESULT: device NOW ENUMERATES 0e8d:20ff "Phh-Treble Go" again => second-stage init runs and
configures the USB gadget. Immediately before this (phh A12 + adb-patched vendor, stale
vbmeta_system) it enumerated NOTHING. So blanking vbmeta_system DID let it get further.
BUT it still hangs on the logo. Same wall: init runs, gadget configured, then nothing.
ALSO LEARNED: a 20ff gadget means usb.config is NOT "adb" — so the vendor build.prop patch
(section 15c) is being OVERRIDDEN by the GSI's own props. Vendor-side usb.config edits are
therefore useless on phh; the GSI wins.

### 17i. NEXT STEP — patch the GSI image itself to be debuggable (NOT YET TRIED)
ro.debuggable is a ro. prop: FIRST setter wins, and /system/etc/prop.default (inside the GSI)
loads BEFORE vendor. That is why every vendor-side attempt failed. Patch the GSI offline instead:
    debugfs -R "dump /system/etc/prop.default work/gsiprop.txt" firmware/gsi_a12_arm64ab.img
    # set ro.debuggable=1, ro.adb.secure=0, persist.sys.usb.config=adb
    # write back with debugfs (rm + write + sif mode/uid/gid + ea_set security.selinux)
    # then: fastboot flash system <patched>   (via fastbootd)
Byte-preserving in-place edits (as used successfully on the vendor image, section 15c) are safest:
find the offsets with `grep -abo` on the raw image and keep every replacement the same length.
If ro.debuggable=1 takes, adbd runs, the FFS adb gadget binds, and we finally get logcat — which
is the one thing that would explain the hang (candidates: SurfaceFlinger/HWC deadlock, or
system_server crash-loop; the static Cwowdefu logo is LK's splash, never replaced, which is
consistent with SurfaceFlinger never taking over the display).

### 17j. *** IMPORTANT: the GSI ALREADY has every adb prop set — so 15b/15c were a red herring ***
Dumped /system/build.prop out of firmware/gsi_a12_arm64ab.img (debugfs):
    ro.build.type=userdebug      ro.debuggable=1
    ro.adb.secure=0              persist.sys.usb.config=adb
So the phh GSI is ALREADY userdebug, already adb-enabled, already auth-disabled. All the
vendor-side usb.config/ro.debuggable patching in 15b/15c/17i was UNNECESSARY — do not repeat it.
(The vendor's persist.sys.usb.config=none only matters if the GSI did not set it; phh does.)
AND YET adbd still does not run and the gadget still comes up as 0e8d:20ff with a SINGLE
class-03 (HID) interface bound to usbhid.
=> An Android configfs gadget with the adb function would be class FF (vendor-specific), not HID.
   So 0e8d:20ff is very likely a MediaTek KERNEL-level gadget, NOT Android's configfs gadget.
   If so, the "Phh-Treble Go" product string is the only evidence userspace ran, and it may be
   less conclusive than assumed — userspace may be dying EARLIER than section 15 concluded.
   RE-EXAMINE THIS ASSUMPTION before building more theory on "second-stage init ran".
   Check: when 20ff is up, `cat /sys/bus/usb/devices/*/product` and the interface class
   (7-1:1.0 bInterfaceClass). class 03 = HID = not adb.

### 17k. Honest position at end of session 5
Mechanically the device is fine: LK, preloader, BROM, fastboot, fastbootd, recovery and full raw
flash all work, and every partition is backed up. The single unsolved problem is that NO GSI
completes boot, and we still have no logcat. Best current evidence: boot reaches at least LK+kernel
(recovery and fastbootd both run from the same kernel), the GSI hangs with LK's splash still on
screen, and nothing in userspace ever brings up an adb gadget despite correct props.
Highest-value next actions, in order:
 1. Determine whether 0e8d:20ff is a kernel gadget or Android's (see 17j). This decides whether
    userspace runs at all and would redirect the whole investigation.
 2. Get a real console. The only untried route left is a TWRP/OFRP build for this exact board —
    device trees exist (hxxzqlh/twrp_device_ZYB_ZPD1202, pola125/...zyb_tb8788p1_64_wifi_k419,
    plus prebuilt kernel+dtb) but NO prebuilt image exists anywhere; it must be built, or built
    via pola125's GitHub Actions recovery builders. TWRP would give a real root shell, /data
    mount test, and /sys/fs/pstore access — everything we have been unable to get.
 3. Only then resume GSI attempts, using the phh lineage (the others are strictly worse: 17e).

