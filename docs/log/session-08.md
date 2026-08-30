# Log — session 8 (2026-08-26): lk_crash state + force_normal_boot

**Validity: MIXED.** 20a (lk_crash persists in PMIC/RGU registers) is real and was later resolved.
20f (force-off and MTK text menu) folded into `docs/01-access.md`. 20b/20c reflect a boot
configuration that no longer exists.

---

# ============================================================================
# SECTION 20 — 2026-08-26 (session 8). lk_crash STATE + force_normal_boot BLOCKER.
# ============================================================================
READ THIS SECTION AFTER 19. It supersedes parts of 18i/18l/19c/19d.

## 20a. lk_crash STATE — PERSISTS IN PMIC/RGU HARDWARE REGISTERS
The `lk_crash` bootreason is NOT cleared by:
  - Erasing the `para` partition (done, did not help)
  - `set_active a` (slot retry count=7, slot not unbootable)
  - Full power cycles (VolUp+VolDown+Power held 15+ seconds)
  - Writing a new boot image via mtkclient DA
  - Writing a clean para backup

It IS cleared ONLY by a proper successful boot that completes init and reaches the OS.
The registers live in the PMIC/RGU (Power Management IC / Reset Generation Unit), not in flash.

CONSEQUENCE: every power cycle from this state enters fastbootd after ~5 seconds on logo.
The only way to get a normal boot is to bypass the lk_crash check — which `fastboot boot <img>`
does (loads from RAM, skips LK's flash-image validation).

## 20b. "boot image is NULL" — LK REJECTS MODIFIED BOOT IMAGES ON FLASH (expdb16)
expdb16 contains LK console output showing:
    boot image is NULL
    panic: boot image decapsulate fail!
LK validates the boot image CRC/format when loading from flash. Modified boot images
(repacked ramdisk, changed cmdline) can fail this check under certain conditions.
The FIRST boot in the ring was from `fastboot boot` (RAM boot, no flash validation) — it worked.
The SECOND boot tried to load boot_a from flash and got "NULL" — LK rejected it.
lk boot mode = 2 (fastbootd), lk boot reason = 4 (lk_crash).

NOTE: This does NOT always happen. boot_goodkeys.img (same modified format) DID boot from flash
in expdb14. The difference may be related to the lk_crash state or the specific boot sequence.

## 20c. force_normal_boot=1 — TRIGGERS FULL MOUNT → HANGS AT LOGO
Two parallel experiments with force_normal_boot=1:

1. boot_permcmdline.img (force_normal_boot=1 + selinux=permissive):
   - Kernel boots, first stage mounts super (dm-1, dm-2), SELinux compiles
   - avc denial shows permissive=0 (permissive NOT applied despite bootconfig)
   - touch probe at ~4.4s, then CLEAN SHUTDOWN (SCSI cache sync, LED off at 0V)
   - Battery 3479mV under load → likely brownout at boot-current spike

2. boot_forceboot.img (force_normal_boot=1, NO selinux=permissive):
   - Stuck on logo, no USB gadget, no shutdown, no reboot
   - First-stage init starts but stalls somewhere in the mount/SELinux/TKUINIT path
   - Without permissive, the tkuinit SELinux denials block TA loading → boot hangs

KEY INSIGHT: `force_normal_boot=1` tells init to do the FULL first-stage mount of super
partitions + SELinux policy compile. This is where the TEE/TKUINIT problem lives.
Without `force_normal_boot=1`, first-stage mount is SKIPPED and init goes directly to
recovery mode (because the device was last in recovery).

## 20d. WITHOUT force_normal_boot — DEVICE GOES TO RECOVERY
boot_goodkeys.img (no force_normal_boot, no selinux=permissive):
  - In expdb14: booted normally, reached adbd, adbd sent `reboot,bootloader`
    (this was BEFORE lk_crash was set)
  - After lk_crash was set: device goes to RECOVERY mode instead of normal boot
  - Recovery's adbd crashes: `shell_service.cpp:380] Could not set SELinux context
    for subprocess` → SIGABRT. No adb shell in recovery.
  - What DOES work in recovery: adb SYNC service (`adb ls`, `adb pull`), `adb reboot`

The recovery-to-normal path is blocked by lk_crash. The normal-boot path (force_normal_boot=1)
is blocked by the TEE/SELinux issue.

## 20e. EXPDB CAPTURES EXPANDED
expdb14: boot_goodkeys.img, normal boot (before lk_crash), adbd ran, reboot,bootloader,
          6 AVC denials (0 from tkuinit)
expdb15: lk_crash bootreason → LK enters fastboot after ~5s on logo
expdb16: "boot image is NULL" + "boot image decapsulate fail" from LK. Boot loop diagnostic.
          First boot = fastboot boot (RAM, worked). Second boot = flash (rejected).
expdb17: boot_permcmdline.img, PowerKey boot, force_normal_boot=1 + selinux=permissive,
          permissive=0, touch probe at 4.4s, clean shutdown at ~13s (battery brownout?)

## 20f. FORCE-OFF AND MTK TEXT MENU NOTES
- Force-off: hold ALL THREE buttons (VolUp + VolDown + Power) for 15+ seconds
  VolUp+Power alone may not work when device is in certain states
- MTK text menu: VolUp+Power from KPOC should show menu with Fastboot option
  User reports this combo sometimes fails when device is in certain states
- USB mode IDs:
  0e8d:0003 = BROM
  0e8d:2000 = Preloader
  0e8d:2001 = KPOC
  0e8d:201c = Fastboot/fastbootd
  0e8d:4ee1 = Android adb
  0e8d:e616 = MediaTek wireless chip (not useful for boot)

## 20g. STATE AT END OF SESSION 8
  boot_a        = work/bootmod/boot_goodkeys.img (just flashed via mtkclient DA, verified)
  vendor_boot_a = work/vendor_boot_permcfg.img (bootconfig permissive, from session 7)
  vendor        = work/vendor_a_nofbe.img (FBE stripped)
  system_a      = phh A12 GSI (gsi_a12_arm64ab.img)
  para          = clean backup restored (normal boot)
  lk_crash      = PERSISTS in PMIC/RGU registers (not cleared by any flash operation)
  Device: connected to USB, just finished mtkclient DA flash
  Battery: unknown (was 3.479V under load at end of session 6; may have charged since)

## 20h. NEXT STEPS (supersedes 19d)
The device is connected. boot_goodkeys.img is on boot_a.
boot_goodkeys.img has NO force_normal_boot=1, so:
  - If lk_crash is still set: device will enter fastbootd after ~5s on logo
  - If lk_crash was cleared somehow: device will go to recovery mode (no force_normal_boot)

Immediate actions:
  1. Check device state: `fastboot getvar current-slot` and `fastboot getvar battery-voltage`
  2. If in fastboot/fastbootd: flash boot_forceboot.img (force_normal_boot=1 only, no permissive)
     and test whether it hangs or boots. This isolates whether the hang is from
     SELinux/TKUINIT (permissive needed) or from something else.
  3. If permissive IS needed: the bootconfig approach (vendor_boot_permcfg.img) showed permissive=0
     in the single captured denial. Options:
     a. Try kernel cmdline permissive again (was rejected by LK in session 6 — may have been
        a different issue; boot_permcmdline.img DID get permissive=0 in expdb17)
     b. Patch the GSI's sepolicy directly (debugfs on gsi_a12_arm64ab.img)
  4. The lk_crash state can ONLY be cleared by a successful boot. To boot at all with lk_crash:
     `fastboot boot <img>` bypasses LK's check. Use this to test images.
  5. Once a working boot combination is found, flash it and let it boot fully to clear lk_crash.

