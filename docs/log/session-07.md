# Log — session 7 (2026-08-26): permissive boot analysis

**Validity: DEAD END.** The whole permissive-SELinux line of attack is closed — see 24b and
`docs/05-eliminated.md`. Kept for the expdb console-analysis technique only.

---

# ============================================================================
# SECTION 19 — 2026-08-26 (session 7). PERMISSIVE BOOT ANALYSIS.
# ============================================================================

## 19a. expdb13 console analysis — permissive boot mostly overwritten
expdb13.bin (read 19:32 Aug 26) contains the permissive boot's console at offset ~19,017,322,
but subsequent KPOC power cycles (kernel_charging_boot at offsets ~19,471,016+) overwrote most
of it. Extracted to work/expdb13_permboot_v2.txt (5221 lines).

WHAT THE CAPTURED RECORD SHOWS:
  - First-stage init started, fstab mounted, super logicals mounted (dm-1, dm-2)
  - SELinux policy compiled successfully (GSI sepolicy differs from vendor, recompiled)
  - ONE avc denial: init searching bootstrap dir, scontext=u:r:kernel:s0, permissive=0
  - NO second-stage init output visible (record truncated by ring wrap)
  - NO tkuinit, NO load-TA-failed, NO keystore2, NO wait_for_keymaster, NO Reboot start
  - Device sat idle then was force-powered-off ("Long press shutdown" at line 728)
  - Next record in ring is a preloader/LK boot (the power-cycle to read expdb)

CRITICAL FINDING: The single avc denial says `permissive=0`, meaning the kernel did NOT put
the system in permissive mode despite `androidboot.selinux=permissive` being in the bootconfig.
The 130 tkuinit denials from the enforcing boot (expdb9) are absent — but this may simply mean
the record was truncated before tkuinit started, not that tkuinit ran without denials.

CONCLUSION: The permissive bootconfig test is INCONCLUSIVE. The console was destroyed before
we could see whether the boot reached second-stage init, whether tkuinit loaded the TA, or
whether keystore2 started. The `permissive=0` in the single captured denial is worrying.

## 19b. What changed vs enforcing boot
  - enforcing boot (expdb9): rebooted to recovery at ~5 min (vold/keystore2 failure)
  - permissive boot (expdb13): sat on logo 10+ min, no reboot, no USB gadget
  The change is likely from the FBE-stripped vendor (no cryptfs/init_user0 failure), NOT from
  permissive mode, since permissive appears not to have been applied.

## 19c. STATE AT END OF SESSION 7
  Device: NOT connected to USB. No enumeration visible.
  Battery: was 3.479V under load at end of session 6; likely flat or very low.
  Flash contents: same as 18l (vendor_boot_permcfg.img, boot_goodkeys.img, etc.)
  expdb: expdb11-13.bin captured; permissive boot console partially in expdb13 at offset ~19M.
  Session ended: rate limit at 23:33 UTC Aug 26. User said "ran out of Claude Code".

## 19d. NEXT STEPS (supersedes 18i)
  1. *** CHARGE THE DEVICE *** — wall charger, powered off, several hours.
     Verify: fastboot getvar battery-voltage (want >4.0V) / battery-soc-ok.
  2. Get to fastboot (VolUp+Power menu). From there everything is remote.
  3. PERMISSIVE VIA BOOTCONFIG MAY NOT WORK — the single captured denial says permissive=0.
     Two options:
     a. RE-TEST permissive: boot the device, let it reach the logo, then IMMEDIATELY enter
        fastboot (VolUp+Power) WITHOUT power-cycling, and read expdb from preloader window.
        This preserves the console ring. Then analyze whether tkuinit/TA loaded.
     b. PATCH THE GSI'S SEPOLICY DIRECTLY instead of relying on bootconfig permissive:
        - debugfs on firmware/gsi_a12_arm64ab.img
        - grant u:r:tee:s0 read permission on default_prop
        - This is a targeted fix rather than whole-system permissive
  4. Consider the libpuresoftkeymasterdevice.so angle (section 18e item 1a): vendor ships a
     software keymaster. If we can make keystore2 use it instead of the TEE HAL, the whole
     TEE problem is sidestepped.
  5. TWRP remains an option for getting a real root shell (section 17k item 2), but requires
     building from device trees (no prebuilt exists).

