# Log — session 0 (2026-08-23): initial findings journal

**Validity: EARLIEST NOTES, SEVERAL CLAIMS SUPERSEDED.** Notably "BROM unreachable" is wrong (BROM
is reachable, see `docs/01-access.md`) and the "incomplete GSI install + bad vbmeta" working
hypothesis was overtaken by the TEE/init findings in `docs/04-findings.md`. The device identity,
USB mode IDs, and force-off recipe here are correct and folded into `docs/02-device.md`.

---

# Cwowdefu P12W — device facts

- Model string: Cwowdefu P12W
- ASIN: X003RJF9TJ
- Build: 12/SP1A.210812.016/20230818SMR2  (Android 12, security patch 2023-08-18)
- SoC: MediaTek MT8183 (octa-core)
- RAM/ROM: 6GB / 128GB
- USB serial: P11WAMZ230800161
- Recovery-mode USB ID: 18d1:d001  (interface ff/42/01 = adb only)
- Bootloader: UNLOCKED (Orange State warning on boot)

## Symptom
Bootloops. Reaches stock Android recovery. Orange State warning shown.
Cause: partitions erased in fastboot during a rooting attempt; no backup was taken.

## Access notes
- systemd uaccess grants `user:altair:rw-` ACL on the USB node -> no root needed for USB.
- adb reports `unauthorized`; stock recovery offers no RSA-accept dialog.
- lk_crash bootreason persists in PMIC/RGU hardware registers — survives power cycles,
  para erase, and set_active. Only a proper successful boot clears it.
- force_normal_boot=1 triggers full first-stage mount → SELinux/TKUINIT block → hangs at logo.
  Without it, first stage mount is skipped and boot proceeds (but goes to recovery mode).
- androidboot.selinux=permissive in kernel cmdline does NOT result in permissive=1 in
  AVC denials for kernel-domain processes in first stage. Bootconfig approach also showed
  permissive=0 in the single captured denial.
- Force-off: hold ALL THREE buttons (VolUp + VolDown + Power) for 15+ seconds.
  VolUp+Power alone may not work in certain states.
- USB mode IDs:
  0e8d:0003 = BROM, 0e8d:2000 = Preloader, 0e8d:2001 = KPOC,
  0e8d:201c = Fastboot/fastbootd, 0e8d:4ee1 = Android adb,
  0e8d:e616 = MediaTek wireless chip (not useful for boot)
- Recovery adbd crashes: `shell_service.cpp:380] Could not set SELinux context for
  subprocess` → SIGABRT. adb SYNC service works (adb ls, adb pull).
- `fastboot boot <image>` bypasses LK's lk_crash check and boots from RAM.

## User recollection (2026-08-23)
- Remembers "messing with vbmeta".
- Remembers **trying to flash a GSI after rooting didn't work**.  <-- key clue
- Shell history unavailable: the PC used for the attempt has been wiped.

## Working hypothesis (Phase 3)
The bootloop is an incomplete/mismatched GSI install, NOT wholesale partition loss:
1. A GSI replaces only the `system` logical partition inside `super`.
   Stock `vendor` / `odm` / `product` are therefore probably still intact.
   Those are the device-specific parts that would be unobtainable.
2. `vbmeta` was erased or written with a mismatched image, so Android Verified
   Boot fails -> bootloop. Recovery still works because it lives outside that chain.

### Why this is recoverable without Cwowdefu factory firmware
`nixpkgs#android-tools` ships avbtool + lpdump/lpmake/lpunpack/lpadd.
A verification-disabling vbmeta can be GENERATED, not downloaded:
    avbtool make_vbmeta_image --flags 2 --padding_size 4096 --output vbmeta.img

### Evidence still needed to confirm/refute
- Is `vbmeta` actually zeroed/invalid?
- What logical partitions exist inside `super`, and their sizes? (fastbootd + lpdump)
- Is the device A/B or A-only? Which GSI variant would match?

## Tooling confirmed working
- nixpkgs#android-tools 37.0.0 -> adb, fastboot, avbtool, lpdump, lpmake,
  lpunpack, lpadd, lpflash, mkbootimg, unpack_bootimg, simg2img, img2simg
- nixpkgs#mtkclient 2.1.4.1 (BROM path; handshake not yet achieved)
- NO avbtool as a standalone nixpkgs attr - it comes from android-tools.
- NO sp-flash-tool in nixpkgs.

## Low-level access findings (2026-08-23)
- BROM mode (0e8d:0003) NEVER enumerated, across many attempts and key combos.
  => Button-combo BROM entry is NOT available on this unit. Would need a hardware
     TEST POINT (short pad to GND while connecting USB) = disassembly.
- Preloader (0e8d:2000) DOES enumerate for ~5s on every boot cycle.
  CDC-ACM device (if 02/02/01 + 0a/00/00). cdc_acm kernel module claims it.
  mtkclient finds the port in BOTH usbfs and --serialport mode, but the
  handshake ALWAYS fails ("Status: Handshake failed, retrying...").
  Likely the preloader handshake window is too short / USB DL mode restricted.
- /dev/ttyACM* never observed appearing.
- mtkclient usb_ids.py portconfig accepts 0e8d PIDs {0003,6000,2000,2001,20FF,3000}.
  The laptop's internal BT (0e8d:e616) is NOT matched - it was not the interference.

## Decision point
Pivoted to the pragmatic step: stock recovery "Factory data reset".
Rationale: device reports "Can't load Android system. Your data may be corrupt."
= /data mount/decrypt failure, consistent with `fastboot erase userdata`
(erases blocks, does NOT create a filesystem). Factory reset formats it.
Factory reset CANNOT touch nvram/nvdata/protect1/protect2, so the absent
backup does not gate this action.

## RULED OUT: /data corruption (2026-08-23)
User reports factory data reset was ALREADY tried before this session, without effect.
Re-confirmed live: pressed Factory data reset -> device off bus at t+5s, back in
recovery (18d1:d001) by t+25s. Far too fast for a genuine /data format + boot attempt.
=> The system never gets far enough to mount /data. /data is NOT the root cause.
=> Remaining suspects: GSI in `super`, and/or invalid `vbmeta`. Both need RAW WRITE
   access to repair.

## Access routes remaining
1. fastboot  - not yet reached. Try MTK text boot menu: device off+unplugged,
   hold VolUp+Power, release Power, keep VolUp. Menu text appears top-left.
   MTK convention: VolUp cycles options, VolDown selects.
2. TEST POINT -> BROM. Standard MT8183 unbrick. Requires opening the case and
   shorting a pad to GND while connecting USB. Definitive.
3. Deep flash cable - same as (2) without disassembly, must be purchased.

adb remains `unauthorized` in recovery; stock recovery shows no RSA prompt,
so adb cannot be used for anything.

## BREAKTHROUGH + new state (2026-08-23, later)
### BROM confirmed WORKING (earlier claim of "never appears" was WRONG)
usbwatch2 caught 0e8d:0003 twice. mtkclient connected and ran the exploit:
    Preloader - CPU: MT6771/MT8385/MT8183/MT8666 (Helio P60/P70/G80)
    Preloader - Brom payload addr: 0x100a00
    Preloader - DA payload addr:   0x201000
    Preloader - Target config:     0x0      <-- SBC/SLA/DAA ALL DISABLED
    Preloader - Jumping to 0x200000: ok.
Entry method that works: FULL power off (unplug, hold Power 20-30s), then hold
VolUp+VolDown+Power ALL THREE, plug USB while holding, keep holding 15-20s.
Releasing Power early does NOT work - the long Power hold forces the reset that
triggers BROM on the next power-on.

### The udev rule was the real unlock
Before rule: 0e8d:0003 -> mtkclient "Couldn't get device configuration" (EACCES).
After rule:  0e8d:0003 perm=crw-rw-rw- and mtkclient connected fine.
systemd uaccess covers 18d1:d001 but NOT 0e8d:*. Rule used (temporary, /run):
    SUBSYSTEM=="usb", ATTR{idVendor}=="0e8d", MODE="0666", TAG+="uaccess"

### Current state (2026-08-26, session 9)
boot_a = work/bootmod/boot_goodkeys.img (adb keys, stock fstabs, no force_normal_boot)
vendor_boot_a = work/vendor_boot_permcfg.img (bootconfig permissive)
vendor = work/vendor_a_nofbe.img (FBE stripped)
system_a = phh A12 GSI — PATCHED in firmware/gsi_a12_arm64ab.img
  (plat_sepolicy.cil has added: allow tee default_prop (file (read getattr map open)))
Sparse GSI ready: /tmp/gsi_a12_patched.img (2393171352 B, for fastboot flash system)
lk_crash = persists in PMIC/RGU registers (not cleared by any flash operation)
Device: cycling through preloader (0e8d:2000), cannot reach fastboot
Battery: unknown, likely low (needs wall charging)

## CRITICAL: storage is UFS, not eMMC (2026-08-23)
    DAXFlash - UFS LU0 Size: 0x1dcb000000   (~128 GB, main)
    DAXFlash - UFS LU1 Size: 0x400000       (4 MB boot LU)
    DAXFlash - UFS LU2 Size: 0x400000       (4 MB boot LU)
    DAXFlash - DRAM config needed for: ad014839485131354145434d41444152
hex tail decodes to ASCII "H9HQ15AECMADAR" = SK Hynix part number.

### Consequences
1. `stage2` route is DEAD. stage2.py only implements init_emmc(); on UFS it fails
   with USB Overflow / "Error on getting data" / init_emmc unpack errors.
   `mtk plstage` DOES load the payload fine (Successfully loaded stage2), but the
   payload cannot talk to UFS. Not a timing problem - unsupported storage type.
2. mtkclient's AUTOMATIC preloader search is eMMC-only. In xflash_lib.py:
       if emmc_info is not None:
           if emmc_info.cid[:8] in data: ... try this preloader
       else:
           warning("No emmc info, can't parse existing preloaders.")
   So on UFS it never matches anything -> endless "Emi data NOT accepted".
   Supplying --preloader <file> explicitly uses extract_emi() and DOES work on UFS.

### The DA itself is fine
It loads, enumerates UFS, and reports exactly what it lacks: DRAM config.
Only the EMI/DRAM blob is missing.

## Working access recipe (IMPORTANT)
- BROM is NOT reachable on this device. `crash` always returns "Detected regular mode!"
- PRELOADER mode IS reliable, but only with a FRESH handshake window:
      unplug USB -> hold Power 15-20s (force off) -> replug, PRESS NOTHING
  A stale preloader that has sat for a while will always fail the handshake.
- `mtk plstage` succeeded this way:
      Sent stage2 to 0x40001000, length 0x4658 / Jumping to 0x40001000: ok.

## Current approach: read preloader out of SRAM
Device reports Mem read auth: False, so raw reads are unrestricted.
mtkclient's dump_preloader_ram() reads preloader.read32(0x200000,...) but is gated
behind `if mtk.config.is_brom` which we can never satisfy. `mtk peek` exposes the
same primitive with no BROM gate:
      mtk peek 0x200000 0x40000 --filename firmware/preloader_ram.bin
Preloader magic to look for: 4D 4D 4D 01 38 00 00 00 ; length at +0x20 ;
"MTK_BLOADER_INFO" marker holds the original filename at +0x1B.
Then: mtk printgpt --preloader firmware/preloader_ram.bin

## Bundled resources
838 preloaders in Loader/Preloader/ - includes preloader_asus8183_adol_p030.bin
(MT8183) and many oppo6771 ones. NO exact H9HQ15AECMADAR match. These are the
fallback if the SRAM dump fails (try via --preloader, one per fresh window).

## PRELOADER DUMPED FROM SRAM (2026-08-23 17:44) - SUCCESS
Method: fresh replug window -> mtk plstage -> stage2 memread 0x200000 768KB
(13s total; memread does 0x100B chunks vs read32 word-at-a-time).
GFH magic NOT at offset 0 - found at SRAM dump offset 0xF10.
Declared length 284724 B at GFH+0x20. Extracted -> firmware/preloader_gfh.bin
Verified: magic 4d4d4d01..., MTK_BLOADER_INFO at +278644.
Original filename: preloader_tb8788p1_64_wifi_k419.bin
=> ODM board = TB8788P1 (Shenzhen white-label). Search ROMs under this name!
## FULL FLASH ACCESS (2026-08-23 18:15) - GPT READ VIA OWN PRELOADER
`mtk printgpt --preloader firmware/preloader_gfh.bin` SUCCEEDED.
=> The dumped preloader's EMI blob configures DRAM correctly; DA boots; UFS
   fully readable/writable. No factory firmware needed for repair.

### CRITICAL mtkclient usage rule learned
Commands that boot the DA (printgpt, r, w, rl...) must be started BEFORE the
device is plugged in ("listen-first"). If the device enumerates before mtk
starts, the DA path skips preloader.init() and prints
"Please disconnect, start mtkclient and reconnect." and exits rc=0.
(plstage/memread are immune - their codepath always handshakes.)

### Partition table highlights (full table in logs/printgpt_preloader.log)
- vbmeta_a        @0x11500000 (8MB)     vbmeta_b        @0x26a00000 (8MB)
- vbmeta_system_a @0x11d00000           vbmeta_vendor_a @0x12500000
- boot_a          @0x33200000? see log  boot_b          @0x33200000+...
- super           @0x3c000000, 6GB (0x18000000)
- userdata        @0x1bc000000 (~112GB)
- otp             @0x1dc74f8000 (43MB), flashinfo last
- A/B slots confirmed. Total disk 0x1dcb019000 sectors.
- NOTE: no init_boot partition => Android 12 layout.

### Backup in progress
backup_all.sh reads 44 partitions in ONE DA session -> backup/*.bin
(gpt, all vbmetas, boots, vendor_boots, dtbos, lks, tees, sspm/scp/spmfw/gz,
md1img, logo, para, proinfo, seccfg, sec1, frp, nvram, nvdata, nvcfg,
protect1/2, persist, metadata, expdb, boot_para, otp, flashinfo).
Excluded: super (separate 6GB pass if needed), userdata, md_udc.

### Twin-device intel (same board tb8788p1)
XDA thread "Bricked Boss's Mediatek MT8183 chinese tablet with ab partition"
= MUSTMAX TZM11 Pro, product tb8788p1_64_bsp_k419 - same board family.
Its owner found no exact ROM either; candidates mentioned:
Chuwi HiPad Plus (MT8183, Chuwi publishes ROMs openly), Blackview Tab 11 WiFi.
GitHub TWRP trees: Tonyha7/twrp_tb8788p1_64_bsp, Jorfei8/tb8788p1_64_bsp
(Skyworth Swaiot AIP10A). Device trees may contain scatter/preloader refs.

## BACKUP COMPLETE + DAMAGE AUDIT (2026-08-23 18:20-18:50)
backup_all.sh read all 43 partitions in one DA session (~30MB/s).
- vendor_boot_a AND vendor_boot_b: ALL-ZERO. => THE brick cause.
- ALL B-slot firmware erased: boot_b dtbo_b gz_b lk_b md1img_b scp_b spmfw_b
  sspm_b tee_b vbmeta_b vbmeta_system_b vbmeta_vendor_b. Cosmetic (slot A active).
- vbmeta_a Flags:3 / system_a+vendor_a Flags:2 = user's disable-AVB writes; valid AVB, helps us.
- boot_a valid ANDROID! image. Stock vendor_a intact. metadata/sec1 blank (regenerable/normal).
- otp reads zeros (auth-gated, not evidence of erase).
- NOTE: mtkclient pads partition reads to 8MB - file SIZE is not diagnostic, content magic is.

## SUPER ANALYZED (2026-08-23 18:55)
6GB full read -> backup/super.bin. lpdump:
- virtual_ab_device, v10.2
- system_a ~3.13GB group "default" = USER'S GSI (raw fastboot flash signature)
- vendor_a ~602MB main_a = STOCK INTACT (debugfs verified:
  CWOWDEFU/P12W fp, board tb8788p1_64_wifi_k419, api 31)
- system_b ~93MB = stock system_other (odex), intact
- product_b/vendor_b empty extents; no product_a at all; NO misc partition exists.
Extracted firmware/vendor_a.img + firmware/system_b.img (valid ext4, debugfs-readable).

## REPAIR PLAN (authoritative version lives in HANDOFF.md)
1. Obtain donor vendor_boot for tb8788p1 k419 (twin ROMs / GitHub trees).
2. Verify donor vs boot_a (dtb match via unpack_bootimg).
3. `mtk w vendor_boot_a donor.img --preloader firmware/preloader_gfh.bin` (listen-first!).
4. Boot test: GSI(system_a)+stock(vendor_a) should reach setup wizard.
5. Optional stock restore later (needs twin ROM system image).
=> Full details, recipes, gotchas and inventory: SEE HANDOFF.md (agent handoff doc).

## GSI SEPOLICY FINDINGS (2026-08-26, session 9)
### Key insight: default_prop ≠ exported_default_prop
The GSI's plat_sepolicy.cil grants:
  (allow domain exported_default_prop (file (read getattr map open)))
But tkuinit (u:r:tee:s0) needs `default_prop` (a DIFFERENT type). No rule exists for it.
This is the SELinux fence blocking TA loading.

### The fix
Appended to firmware/gsi_a12_arm64ab.img plat_sepolicy.cil via debugfs:
  (allow tee default_prop (file (read getattr map open)))
Converted to sparse: /tmp/gsi_a12_patched.img (ready for fastboot flash system)

### Vendor CIL structure
vendor_a_nofbe.img has:
  /etc/selinux/precompiled_sepolicy + SHA256 hash files
  /etc/selinux/vendor_sepolicy.cil (968 KB)
Vendor CIL has hal_tee_default but NO rules for u:r:tee:s0 domain.
Hashes won't match GSI → init recompiles from CIL.

## TEE/RPMB RESEARCH (2026-08-26, session 9)
- Baylibre MTK docs: "If we do several flashes with different builds, we may be faced
  with RPMB corruptions. Indeed some metadata are stored in the RPMB and by default if
  a mismatch OP-TEE fails to load Trusted Applications."
  Fix: CFG_REE_FS_ALLOW_RESET=y in OP-TEE build (we can't rebuild OP-TEE).
- phhusson fenrir/ezpad: patches LK to add androidboot.selinux=permissive + NOPs
  image-auth failures + forces verified-boot state to orange.
- LineageOS pepito (MT8183): same TEE chain, fix was kernel RPMB driver config.
- Our LK rejects modified boot images (expdb16 "boot image is NULL" + "decapsulate fail").
  fastboot boot <img> bypasses this check.

## USB MODE IDS (quick reference)
  0e8d:0003 = BROM
  0e8d:2000 = Preloader
  0e8d:2001 = KPOC
  0e8d:201c = Fastboot/fastbootd
  0e8d:4ee1 = Android adb
  0e8d:e616 = MediaTek wireless chip (not useful for boot)
