# Log — session 9 (2026-08-26): sepolicy patch + TEE research

**Validity: MIXED.** 21d (TEE root-cause research) is good background. 21b/21c/21f describe the
GSI sepolicy patch, which is still flashed on the device but was never the blocker. 22a
(bootconfig is inert on kernel 4.19) is a hard, verified fact — see `docs/05-eliminated.md`.

---

# ============================================================================
# SECTION 21 — 2026-08-26 (session 9). SEPOLICY PATCH + TEE ROOT CAUSE RESEARCH.
# ============================================================================
READ THIS AFTER 20. It supersedes 19d/20h as the active next-steps plan.

## 21a. boot_goodkeys.img FLASHED SUCCESSFULLY VIA MTKCLIENT DA
boot_goodkeys.img was written to boot_a via mtkclient DA (mtkclient detected device in
preloader mode 0e8d:2000, completed the flash). The device then cycled through preloader
(0e8d:2000) repeatedly — this is expected with lk_crash: LK enters fastbootd after ~5s on
logo, which may not be visible if the battery is low or the USB cycle is rapid.

## 21b. GSI SEPOLICY STRUCTURE — KEY FINDINGS
Examined firmware/gsi_a12_arm64ab.img (phh A12 GSI):
  - `/system/etc/selinux/plat_sepolicy.cil` — 1.8 MB, 28705 lines, NO precompiled_sepolicy
  - `default_prop` is type `default_prop` (NOT `exported_default_prop`)
  - The GSI grants: `(allow domain exported_default_prop (file (read getattr map open)))`
  - But `default_prop` and `exported_default_prop` are DIFFERENT types
  - NO rule exists granting ANY domain read on `default_prop` (including tee)

Examined work/vendor_a_nofbe.img (FBE-stripped vendor):
  - `/etc/selinux/vendor_sepolicy.cil` — 968 KB
  - `/etc/selinux/precompiled_sepolicy` + SHA256 hash files exist
  - Vendor CIL has `hal_tee_default` (typeattributeset hal_tee) but NO rules for `u:r:tee:s0`
  - No `allow tee default_prop` rules in vendor CIL
  - Hashes won't match GSI platform policy → init should recompile from CIL

## 21c. SEPOLICY PATCH — BUILT AND WRITTEN TO GSI
Root cause of tkuinit denial: GSI's CIL grants read on `exported_default_prop` to all domains,
but tkuinit runs as `u:r:tee:s0` and needs `default_prop` (a DIFFERENT type).

Patch applied to firmware/gsi_a12_arm64ab.img via debugfs:
  1. Extracted plat_sepolicy.cil to /tmp/gsi_patch/
  2. Appended:
     ; Patch: allow TrustKernel TA loader (tee domain) to read default_prop
     ; Without this, tkuinit is blocked from reading properties, TA loading fails
     ; and keymaster never registers, causing boot to stall/hang.
     (allow tee default_prop (file (read getattr map open)))
  3. Deleted old CIL from image: debugfs -w -R 'rm /system/etc/selinux/plat_sepolicy.cil'
  4. Wrote new CIL: debugfs -w -R 'write /tmp/gsi_patch/plat_sepolicy.cil ...'
  5. Verified: tail of CIL in image confirms patch is present

Converted patched GSI to sparse format: /tmp/gsi_a12_patched.img (2393171352 B, magic 3aff26ed)

## 21d. TEE ROOT CAUSE RESEARCH — ONLINE FINDINGS
Baylibre MTK documentation (docs.mediatek.com):
  "If we do several flashes with different builds, we may be faced with RPMB corruptions.
  Indeed some metadata are stored in the RPMB and by default if a mismatch OP-TEE fails
  to load Trusted Applications. Thus the OP-TEE keymaster service fails and the device
  doesn't boot."
  Fix: `CFG_REE_FS_ALLOW_RESET=y` in OP-TEE build (we cannot rebuild OP-TEE).

phhusson fenrir/ezpad GSI fix (GitHub):
  Patches LK binary to:
  1. Add `androidboot.selinux=permissive` to kernel cmdline
  2. NOPs image-auth failure branches in LK
  3. Forces verified-boot state to orange
  Our LK rejects modified boot images (expdb16 "boot image is NULL"), so LK patching
  may be needed as an alternative path.

LineageOS pepito (MT8183) fix:
  Same TEE chain — qseecomd exit 255 → keymaster never registers → keystore2/vold stall.
  Fix was kernel RPMB driver config (`CONFIG_MMC_BLOCK_LEGACY_RPMB`).

## 21e. DEVICE STATE — CYCLING IN PRELOADER
Device shows 0e8d:2000 (preloader) repeatedly. Cannot reach fastboot.
  - mtkclient DA `raw` subcommand does NOT exist (only peek/poke/etc.)
  - Cannot use mtkclient to flash the patched GSI without fastboot or DA write
  - Need to get device into fastboot mode to flash the patched GSI via `fastboot flash system`

Options to get to fastboot:
  1. Force-off (ALL THREE buttons 15+ seconds) → VolUp+Power → MTK text menu → Fastboot Mode
  2. If device is cycling too fast, the battery may be too low to sustain boot
  3. Charge on wall charger (KPOC mode) for several hours, then retry

## 21f. GSI SEPOLICY PATCH — WHY THIS SHOULD WORK
The denial chain from expdb9:
  1. tkuinit (u:r:tee:s0) tries to read default_prop → SELinux denies
  2. tkuinit retries 130 times (1/s) → all denied
  3. tee_ta_rpc_load returns 0xffff0007 "item not found"
  4. keymaster HAL never registers
  5. keystore2 never starts
  6. wait_for_keymaster blocks boot indefinitely

The patch adds exactly one rule: `(allow tee default_prop (file (read getattr map open)))`.
This unblocks tkuinit → TA loads → keymaster registers → keystore2 starts → boot proceeds.

Combined with vendor_boot_permcfg.img (bootconfig permissive), this provides defense in depth:
even if the targeted patch is insufficient, system-wide permissive should catch any remaining
denials for the tee domain.

## 21g. STATE AT END OF SESSION 9
  boot_a        = work/bootmod/boot_goodkeys.img (just flashed via DA, verified)
  vendor_boot_a = work/vendor_boot_permcfg.img (bootconfig permissive)
  vendor        = work/vendor_a_nofbe.img (FBE stripped)
  system_a      = phh A12 GSI — PATCHED in firmware/gsi_a12_arm64ab.img
                   (plat_sepolicy.cil has tee+default_prop allow rule)
  para          = clean backup restored (normal boot)
  lk_crash      = PERSISTS in PMIC/RGU registers
  Sparse GSI    = /tmp/gsi_a12_patched.img (ready for fastboot flash system)
  Device: cycling through preloader (0e8d:2000), cannot reach fastboot
  Battery: unknown, likely low (needs wall charging)

## 21h. NEXT STEPS (supersedes 20h)
  1. *** CHARGE THE DEVICE *** — wall charger, powered off, several hours.
     Verify: fastboot getvar battery-voltage (want >4.0V) / battery-soc-ok.
  2. Get to fastboot (VolUp+Power menu). From there everything is remote.
  3. Flash the patched GSI: `fastboot flash system /tmp/gsi_a12_patched.img`
     (via fastbootd — `fastboot reboot fastboot` from bootloader fastboot)
  4. Boot with force_normal_boot=1 to trigger full first-stage mount:
     `fastboot flash boot work/bootmod/boot_forceboot.img`
  5. Boot normally (cable OUT → press Power → plug USB ~30s after logo → hands off 5 min)
  6. If boot succeeds: lk_crash clears, everything becomes easy.
  7. If still fails: read expdb (one boot, one read per 18c.6 rules) and diff against expdb9.
  8. Alternative paths if GSI sepolicy patch is insufficient:
     a. Patch vendor vendor_sepolicy.cil to add tee allow rule
     b. Investigate libpuresoftkeymasterdevice.so (software keymaster sidestep)
     c. Patch LK binary like fenrir/ezpad (add permissive cmdline + NOP auth checks)

# ============================================================================
# SECTION 22 — 2026-08-26 late. WHY BOOTCONFIG PERMISSIVE CAN NEVER WORK HERE.
# ============================================================================

## 22a. *** BOOTCONFIG IS UNSUPPORTED ON THIS KERNEL — STOP RETRYING IT ***
Sections 19a, 20c and 21f all observed `permissive=0` in avc denials despite
`androidboot.selinux=permissive` being in vendor_boot's bootconfig, and treated it as
unexplained. The explanation is definitive:
    THIS KERNEL IS 4.19.191.  Bootconfig (CONFIG_BOOT_CONFIG, /proc/bootconfig) landed in
    Linux 5.6 and Android only consumes it from GKI 5.10+ (Android 12 on 5.10+).
    On a 4.19 kernel the vendor_boot bootconfig section is SILENTLY IGNORED.
PROOF (session 6, work/expdb12.bin): the actual kernel command line of a boot running
vendor_boot_permcfg.img contains
    bootopt=64S3,32N2,64N2  buildvariant=user  androidboot.slot_suffix=_a
    androidboot.verifiedbootstate=orange  ramoops.mem_address=0x54410000 ...
and NO androidboot.selinux=permissive anywhere. Verify yourself:
    LC_ALL=C strings -n 20 work/expdb12.bin | grep -a 'Kernel command line' | tail -1 | tr ' ' '\n'
=> work/vendor_boot_permcfg.img's bootconfig has NEVER had any effect. Every "permissive"
   result in sections 19-21 was actually an ENFORCING boot. Do not build more bootconfig images.
   Delivering permissive on this device requires the KERNEL CMDLINE (boot_permcmdline.img has it
   — expdb17 confirms LK passes it through) or a patched sepolicy.

## 22b. Correction to 18g: LK does NOT reject the permissive cmdline
Section 18g claimed MTK LK rejects `androidboot.selinux=permissive` in the cmdline because two
images carrying it landed in fastboot. That inference was wrong: expdb10 (@19677555) and expdb17
both show LK LOGGING the full cmdline INCLUDING androidboot.selinux=permissive, i.e. LK builds it
and passes it to the kernel. The fastboot landings were the lk_crash state of section 20a, which
sends the device to fastbootd after ~5 s regardless of which image is installed.
=> The kernel-cmdline route for permissive is VIABLE. 18g's workaround (bootconfig) is not.

## 22c. Consequence for the current plan
The sepolicy patch in 21c is now the PRIMARY fix, not a backup: it is targeted, it is delivered
through a channel that demonstrably works (init recompiles plat_sepolicy.cil because the vendor's
precompiled_sepolicy SHA256 will not match), and it does not depend on permissive at all.
If a permissive belt-and-braces run is still wanted, use work/bootmod/boot_permcmdline.img
(cmdline, works) and NOT work/vendor_boot_permcfg.img (bootconfig, inert).

