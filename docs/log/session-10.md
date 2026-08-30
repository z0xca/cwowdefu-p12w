# Log — session 10 (2026-08-27): verification pass over sessions 7-9

**Validity: HIGH for method, superseded for plan.** 23b (the sepolicy patch violates a neverallow)
and 23d (recurring environment traps) matter. 23d is folded into `docs/01-access.md`, 23f into
`docs/05-eliminated.md`. 23e (two-path plan) is overtaken by session 12.

---

# ============================================================================
# SECTION 23 — 2026-08-27. VERIFICATION PASS OVER SECTIONS 19-22.
# ============================================================================
Every load-bearing claim in 19-22 was re-checked against the actual files. Results below.
Anything marked UNVERIFIED must not be treated as fact.

## 23a. VERIFIED TRUE (commands given so you can re-check)
  Kernel is 4.19.191
      LC_ALL=C strings -n 10 work/expdb12.bin | grep -a 'Linux version 4' | head -1
  A vendor_boot_permcfg (bootconfig) boot has NO permissive in its kernel cmdline  -> 0 matches
      LC_ALL=C strings -n 20 work/expdb12.bin | grep -a 'Kernel command line' | tail -1 | grep -c 'selinux=permissive'
  LK DOES pass a permissive CMDLINE through (so 18g was wrong)
      expdb10 = 1 such cmdline record, expdb17 = 4
  expdb16 really contains 'boot image is NULL' (1) and 'decapsulate fail' (1)
  lk_crash present in expdb15 (4), expdb16 (2), expdb17 (4)
  expdb17 shows permissive=0 five times and permissive=1 ZERO times
  GSI CIL: default_prop is its own type (line 3151); exported_default_prop appears in 13 rules;
      the ONLY 'allow tee default_prop' is session 9's patch
  tee IS in attribute `domain` (CIL line 732); tee is NOT in `coredomain` (line 849)
  All of expdb10..expdb17 exist, 20971520 B each
  Pristine unpatched GSI backup exists and passes integrity: firmware/gsi_a12_arm64ab.img.xz
      (xz -t OK) -> the sepolicy patch is fully reversible
  work/gsi_a12_patched.img is a valid Android sparse image (magic 3a ff 26 ed), 2393171352 B

## 23b. *** NEW RISK NOBODY HAD NOTICED: THE PATCH VIOLATES A NEVERALLOW ***
GSI plat_sepolicy.cil line 14278:
    (neverallow base_typeattr_222 default_prop (file (ioctl read write ... open ...)))
and line 28192:
    (typeattributeset base_typeattr_222 (and (domain ) (not (coredomain ))))
Since `tee` IS in domain and is NOT in coredomain, tee falls inside base_typeattr_222.
Therefore session 21c's rule
    (allow tee default_prop (file (read getattr map open)))
VIOLATES that neverallow.
WHY IT PROBABLY STILL WORKS: AOSP's init compiles the split policy with
`secilc ... -m -M true -G -N ...`, and -N disables neverallow checking. If so the rule compiles
fine at boot.
*** BUT THIS IS UNVERIFIED. *** I extracted /system/bin/init from the GSI and could NOT confirm
the -N argument: the tokens -m -M true -G -N -c -o all appear in `strings` output, but a
NUL-delimited dump shows no standalone "-N" literal, so those hits may be incidental bytes.
Treat "-N is passed" as LIKELY, NOT PROVEN.
FAILURE MODE IF WRONG: secilc fails -> init cannot load sepolicy -> device does not boot at all
(worse than the current failure).
RECOVERY IF IT HAPPENS: reflash the pristine GSI, which is intact:
    xz -dk firmware/gsi_a12_arm64ab.img.xz    # -> firmware/gsi_a12_arm64ab.img (unpatched)
    fastboot flash system firmware/gsi_a12_arm64ab.img     (via fastbootd)
  NOTE: firmware/gsi_a12_arm64ab.img ON DISK IS NOW THE PATCHED ONE (session 9 edited in place).
  The .xz is the only pristine copy. Do not overwrite it.
SAFER ALTERNATIVE IF YOU WANT TO AVOID THE RISK: deliver permissive via the KERNEL CMDLINE
instead (work/bootmod/boot_permcmdline.img — proven to reach the kernel, see 22b) and leave the
GSI sepolicy unpatched. Permissive suppresses the tkuinit denial without touching neverallows.

## 23c. FILE MOVED OUT OF /tmp (it would not survive a reboot)
    /tmp/gsi_a12_patched.img  ->  work/gsi_a12_patched.img   (2393171352 B, sparse, magic ok)
    patched CIL also saved as work/gsi_patched_plat_sepolicy.cil for reference
Anything else you leave in /tmp will be lost — the laptop has rebooted repeatedly during this
project and /run and /tmp are both cleared.

## 23d. RECURRING ENVIRONMENT TRAPS — CHECK THESE FIRST, EVERY SESSION
  1. udev rule dies on every laptop reboot (/run is tmpfs). Symptom: kernel enumerates the device
     and you can see it in /sys, but mtkclient loops "Handshake failed, retrying" forever.
     Check:  ls /run/udev/rules.d/99-mtk.rules
     Fix (needs the human, agent cannot sudo):
       sudo sh -c 'mkdir -p /run/udev/rules.d && echo "SUBSYSTEM==\"usb\", ATTR{idVendor}==\"0e8d\", MODE=\"0666\", TAG+=\"uaccess\"" > /run/udev/rules.d/99-mtk.rules && udevadm control --reload-rules && udevadm trigger'
  2. mtkclient must be FRESH for every attempt. A successful run has ZERO handshake failures.
     Order: device off+unplugged -> start mtk -> WAIT until it is listening -> then the button dance.
  3. NEVER hold Power during a BROM/DA write. PMIC long-presses off at ~10-15 s and kills the
     write mid-flight (this corrupted boot_a once). BROM entry = VolUp+VolDown ONLY.
  4. Plugging USB into a powered-off tablet boots KPOC charging mode, not Android.
     To boot Android: cable OUT -> press Power -> attach USB ~30 s after the logo.
  5. LK refuses to flash on low battery ("low power, need battery charging"). Check with
     fastboot getvar battery-voltage (want >4.0V) — do not trust any on-screen percentage.
  6. expdb is a ~3 MB ring at byte 17,842,178. Each boot costs ~70 KB; a kernel console is
     0.6-1.5 MB. Budget: ONE boot, ONE read. A hung boot that you force-power-off does NOT get
     its console saved — only a boot that ends in a self-reboot (or an LK pass afterwards) does.

## 23e. NEXT STEPS (supersedes 21h) — pick ONE of the two paths, do not stack them
Preconditions for either path:
    a. udev rule present (23d.1)
    b. fastboot getvar battery-voltage  > 4.0V
    c. get to fastboot: force off (all three buttons 15 s) -> VolUp+Power -> menu -> Fastboot Mode

PATH A — sepolicy patch (targeted; carries the 23b neverallow risk):
    fastboot reboot fastboot                       # into fastbootd
    fastboot flash system work/gsi_a12_patched.img
    fastboot reboot bootloader
    fastboot flash boot work/bootmod/boot_forceboot.img    # force_normal_boot=1, no permissive
    fastboot reboot
    Then: cable OUT -> Power -> plug USB ~30 s after logo -> hands off 5 min.
    If it does not boot, suspect 23b and fall back to PATH B.

PATH B — permissive via kernel cmdline (no sepolicy risk; proven delivery channel):
    xz -dk firmware/gsi_a12_arm64ab.img.xz && fastboot flash system firmware/gsi_a12_arm64ab.img
      (only if you want the GSI unpatched; otherwise leave the patched one in place)
    fastboot flash boot work/bootmod/boot_permcmdline.img   # force_normal_boot=1 + permissive
    fastboot reboot
    Expect: this is the ONLY configuration that has ever actually delivered permissive.
    Verify permissive really applied by grepping the next capture for 'permissive=1'
    (every capture so far shows permissive=0, i.e. it was never in effect).

WHAT SUCCESS LOOKS LIKE: boot proceeds past wait_for_keymaster; expdb shows keystore2 starting,
then zygote / SurfaceFlinger / bootanim (all of which have been 0 in every capture to date);
lk_crash clears on the first fully successful boot, after which normal booting resumes.

## 23f. DO NOT REDO THESE (settled, with evidence)
  - Any bootconfig-based permissive image. Inert on a 4.19 kernel (22a).
  - Vendor-side usb.config / ro.debuggable patching. The GSI already sets all of them (18d/17j).
  - Chasing 0e8d:20ff as evidence of anything. It is the vendor's KPOC charger gadget (18c.5).
  - Fixing recovery adb shell. adbd is not in the six domains granted process:setcurrent (18c.3).
  - ramoops/pstore in any form: no ramoops DTB node, expdb pstore slot is uninitialised noise
    (verified again this session: 17466 printable bytes of 917504, zero 8-char runs).
  - Re-reading expdb without a boot in between — it cannot have changed.

