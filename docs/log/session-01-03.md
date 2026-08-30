# Log — sessions 1-3 (2026-08-23): access, backup, first GSI attempts

**Validity: MOSTLY SUPERSEDED.** Section 0 (TL;DR) and section 13 (diagnostic ladder) describe a
world where the hang was thought to be after vold — that is wrong, see `docs/04-findings.md`.
Section 5 (backup inventory) is **actively dangerous**: those backups are truncated, see
`docs/05-eliminated.md`. Sections 1-4, 6, 9, 10 (access recipe, tooling, partition map, super
layout, file inventory, identity) are still accurate and were folded into `docs/01-access.md`
and `docs/02-device.md`.

---

# HANDOFF — Cwowdefu P12W unbrick project

Last updated: 2026-08-27 (session 10, verification pass).
*** START AT SECTION 23 — it verifies or refutes everything in 19-22 and holds the current plan. ***
Read order: 23 (verification + next steps) -> 18 (root cause) -> 20/21 (lk_crash, sepolicy patch).
Sections 0, 11, 13, 15, 16, 17 are early-session era; 18d and 23a/23b list which claims are REFUTED
or UNVERIFIED. Do not trust an unmarked claim from those sections without re-checking it.

## 0. TL;DR status  — READ THIS FIRST
- Device: Cwowdefu P12W tablet, MT8183 (platform string mt6771), UFS 128GB, Android 12 vendor,
  bootloader UNLOCKED. Original brick: user erased partitions in fastboot during root attempt.
- WHAT IS FIXED/WORKING:
  - Full raw flash access via mtkclient + device's own SRAM-dumped preloader (see section 1).
  - Complete backup of all partitions (backup/, backup/super.bin).
  - `vendor_boot_a` REBUILT from device's own DTB+fstab+modules, written + verified.
  - FASTBOOT MODE discovered accessible: force-off -> VolUp+Power -> MTK text boot menu
    (VolUp cycle / VolDown select) -> Fastboot Mode. ALSO fastbootd WORKS (`fastboot reboot fastboot`
    from bootloader fastboot) — this PROVES GSI userspace can execute on this vendor!
  - system_a now contains TrebleDroid ci-20250415 Android 14 arm64-ab vanilla GSI,
    flashed via fastbootd `fastboot flash system` (clean official path).
- WHAT STILL FAILS (THE OPEN PROBLEM):
  - Normal boot hangs at static Cwowdefu logo with BOTH phh-A12 and TD-A14 GSIs.
    After ~2 attempts or timeout it drops to stock recovery (18d1:d001).
  - During the hang: NO USB enumeration at all (no adb/mtp gadget) => userspace halts before
    USB gadget config. Yet fastbootd from the same partition RUNS. Contradiction unresolved.
  - expdb console log of a hung boot showed progress THROUGH: first-stage init, metadata mount,
    dm-1/dm-2 super mounts, SELinux policy compile, second-stage init, apexd, servicemanager,
    vold, userdata mounts. Then console record ends (ring overwritten by later boots).
    Hang is somewhere after vold/userdata: FBE decrypt, zygote, system_server, or display/HWC.
- CURRENT STATE OF DEVICE AT HANDOFF: boot_a contains MODIFIED image (adb props flipped,
  see section 11 item 3) — write reported success but read-back verification INCOMPLETE
  (device left DA mode mid-read). Tablet last seen dropping into recovery.
- NEXT STEP FOR NEW AGENT (in order):
  1. Verify boot_a content = work/bootmod/boot_adb.img (mtk r boot_a, cmp). If not, rewrite via
     `mtk w boot_a work/bootmod/boot_adb.img` (listen-first! section 1).
  2. Boot normally WITH USB CONNECTED to PC; watch for adb device (props ro.adb.secure=0,
     ro.debuggable=1, persist.sys.usb.config=adb are set in ramdisk default.prop).
     If adb appears (even "unauthorized" was seen once — that was recovery's own adbd),
     get root shell -> FULL LOGCAT -> exact hang point.
  3. If adb still silent: try `fastboot reboot fastboot` again to confirm fastbootd path alive,
     then consider flashing a GSI with known-good MTK tablet track record (AndyYan LineageOS
     arm64_ab builds on SourceForge), OR investigate display-less boot theory via logcat once adb works.

## 0a. Honest assessment for the owner
The brick is mechanically repaired (all erased partitions restored/replaced, verified writes,
full backups exist). What remains is a userspace debugging problem with excellent tooling access
(fastboot + fastbootd + mtkclient raw flash + soon root-adb). The tablet may realistically end up
running a GSI rather than original Cwowdefu stock (stock full ROM does not exist publicly;
vendor_a is intact but no stock system_a source was ever found).

## 1. Working hardware-access recipe (MEMORIZE)
The ONLY reliable way into flash:
1. Unplug USB cable.
2. Hold Power 15-20 seconds (forces full power-off).
3. Plug USB back in, PRESS NO BUTTONS.
   -> tablet enumerates as 0e8d:2000 "MT65xx Preloader" for a few seconds (fresh window).
Stale windows (>~1 min old) ALWAYS fail handshake ("Handshake failed, retrying...").

### CRITICAL mtkclient invocation rules
- ALWAYS run listen-first: start the `mtk` command BEFORE plugging the device.
  If device enumerates before mtk starts, DA-boot commands (printgpt/r/w/rl) exit immediately with
  "Please disconnect, start mtkclient and reconnect." and rc=0. (plstage/memread are immune.)
- ALWAYS pass `--preloader firmware/preloader_gfh.bin` (our SRAM dump; supplies EMI/DRAM config for UFS).
  Automatic preloader matching is eMMC-only and never works on UFS.
- ALWAYS run with cwd=/home/altair/Projects/cwowdefu-p12w (hwparam.json lives there).
- Invocation pattern: `timeout N nix shell nixpkgs#mtkclient --command sh -c 'cd /home/altair/Projects/cwowdefu-p12w && mtk <cmd> --preloader firmware/preloader_gfh.bin'`
- Reads run ~30 MB/s. 6GB super took ~4 min. DA session stays alive as long as USB stays plugged;
  when client exits, tablet reboots (back into GSI half-boot = 0e8d:20ff "GMS on ARM64").

### Shell gotchas on this machine
- zsh: NEVER use bare `===` in echo/strings (parsed as command). Use `---`.
- No python/python3/node/jq on PATH. Use grep/sed/dd/od/cmp/tr/wc only.
- `file` command not installed. Use `od -An -tx1` magic checks instead.
- pkill -f '<pattern>' matches YOUR OWN shell command line if it contains the pattern ->
  kills own session mid-command. Use bracket trick: pkill -f '[m]tk-wrapped'.

## 2. Tooling
- nixpkgs#mtkclient 2.1.4.1 -> /nix/store/15rf4ljxz2jrhxg30hn00dmka83il4sc-mtkclient-2.1.4.1/bin/
  binaries: mtk, stage2, mtk_gui, da_parser, brom_to_offs
- nixpkgs#android-tools -> adb, fastboot, avbtool, lpdump, lpunpack, lpmake, lpadd, debugfs, mkbootimg...
  (debugfs runs on extracted ext4 images; avbtool info_image parses vbmeta backups)
- udev rule REQUIRED, VOLATILE (/run = tmpfs): DIES ON EVERY LAPTOP REBOOT.
  Symptom if missing: mtk sees 0e8d:2000 but "Handshake failed, retrying..." forever
  (kernel enumerates fine; mtkclient can't claim interface as non-root).
  Recreate after each laptop boot (one line):
    sudo sh -c 'mkdir -p /run/udev/rules.d && echo "SUBSYSTEM==\"usb\", ATTR{idVendor}==\"0e8d\", MODE=\"0666\", TAG+=\"uaccess\"" > /run/udev/rules.d/99-mtk.rules && udevadm control --reload-rules && udevadm trigger'
  Rule content: SUBSYSTEM=="usb", ATTR{idVendor}=="0e8d", MODE="0666", TAG+="uaccess"
- BROM (0e8d:0003) IS reachable on this unit (contrary to early notes): unplug, hold Power 20-30s,
  then hold VolUp+VolDown+Power ALL THREE and plug USB, keep holding 15-20s. Security all disabled
  (SBC/SLA/DAA/MemReadAuth/MemWriteAuth/Cmd0xC8-blocked all False). HW code 0x788.
  But the preloader-window route above is easier and proven end-to-end.

## 3. How the preloader was obtained (done, reproducible)
1. Fresh window -> `mtk plstage --preloader ...` not needed; actual chain used:
   - watcher script detected fresh window, ran `mtk plstage` (loads stage2 payload into SRAM @0x40001000)
   - then `/nix/store/.../bin/stage2 memread 0x200000 786432 --filename firmware/preloader_ram.bin`
     (memread reads 0x100B chunks over payload protocol; whole 768KB took ~13 s)
2. GFH magic `4d 4d 4d 01 38 00 00 00` found at dump offset 0xF10 (NOT offset 0).
3. Length field (u32 LE) at GFH+0x20 = 284724 bytes. Extracted GFH..GFH+len -> firmware/preloader_gfh.bin
4. Verified: magic ok, "MTK_BLOADER_INFO" at +278644. Original filename inside:
   preloader_tb8788p1_64_wifi_k419.bin  => board = TB8788P1.
5. `mtk printgpt --preloader firmware/preloader_gfh.bin` SUCCEEDED => full flash access proven.

## 4. Partition map (from live GPT; full text in logs/printgpt_preloader.log)
A/B slots. Notable offsets/lengths (bytes, 4096-sector UFS):
- vbmeta_a        @0x11500000 len 8M     vbmeta_b        @0x26a00000
- vbmeta_system_a @0x11d00000            vbmeta_system_b @0x27200000
- vbmeta_vendor_a @0x12500000            vbmeta_vendor_b @0x27a00000
- boot_a @0x33200000 len 64M             boot_b          @0x33200000? see log (B erased anyway)
- vendor_boot_a/b, dtbo_a/b, lk_a/b, tee_a/b, sspm/scp/spmfw/gz/md1img/cam_vpu1-3 _a/b in log
- super @0x3c000000 len 6GB (0x18000000)
- userdata @0x1bc000000 (~112GB)         otp @0x1dc74f8000 (43M, read returns zeros - auth-gated, fine)
- NO misc partition (MTK stores slot/bootmode state in `para`). No init_boot (Android 12 layout).
- Total disk 0x1dcb019000 sectors of 512B.

## 5. Backup inventory (all verified non-empty unless noted)
backup/ : gpt.bin(90112B exact) + 43 partitions. KEY FILES:
- boot_a.bin VALID boot image (ANDROID! magic). md5 ff26467dd5df1b9e1298d9a265d97089
- vbmeta_a.bin valid AVB, Flags:3 (hashtree+verification disabled), chain->system(RIL1),
  hashtree desc for "vendor" ImageSize 262144 (odd but harmless since flags disable checks)
- vbmeta_system_a Flags:2, vbmeta_vendor_a Flags:2
- BLANK (confirmed all-zero, expected): every *_b firmware part, vendor_boot_a AND vendor_boot_b,
  metadata (ok, regenerable), sec1, otp (read-auth gated, not evidence of erase)
- super.bin 6442450944 bytes EXACT full read.
NOTE: all .bin are padded to 8388608B regardless of true partition size (gpt excepted) -
mtkclient read padding; sizes are NOT diagnostic. Content magics ARE reliable.

## 6. super analysis (lpdump backup/super.bin)
- Metadata v10.2, virtual_ab_device, 3 slots of metadata (Virtual A/B).
- system_a: 6564384 sectors (~3.13GB) in group "default"  <- THE USER'S GSI (raw fastboot flash)
- vendor_a: 1233064 sectors (~602MB) in main_a <- STOCK, intact
- system_b: 190920 sectors (~93MB) in main_b <- stock system_other (odex slot), intact, valid ext4
- product_b/vendor_b: empty extents (normal here; no product_a exists at all)
- Extracted: firmware/vendor_a.img (602MB ext4, debugfs-readable),
  firmware/system_b.img (93MB ext4, contains ./system + system-other-odex-marker)
- vendor props (firmware/vendor_a_build.prop): brand CWOWDEFU, model P12W,
  fp CWOWDEFU/P12W/P12W:12/SP1A.210812.016/20230818SMR2:user/release-keys,
  board tb8788p1_64_wifi_k419, platform mt6771, ab_update true, security_patch 2023-07-05,
  first_api_level 31 (VNDK/Treble target 31), abilist arm64-v8a,armeabi-v7a,armeabi

## 7. Repair plan (NEXT STEPS)
Step 1 — OBTAIN donor `vendor_boot` for tb8788p1_64_wifi (or _bsp) k419:
  a. Twin devices sharing board tb8788p1: MUSTMAX TZM11 Pro (product tb8788p1_64_bsp_k419),
     Chuwi HiPad Plus (MT8183; Chuwi publishes ROMs openly). XDA thread:
     "Bricked Boss's Mediatek MT8183 chinese tablet with ab partition" (MUSTMAX owner, same brick).
  b. GitHub TWRP trees: Tonyha7/twrp_tb8788p1_64_bsp (android-9 branch), Jorfei8/tb8788p1_64_bsp
     (Skyworth Swaiot AIP10A). Check for prebuilt vendor_boot.img/preloader/scatter in repo files
     (use raw.githubusercontent.com; blob pages return nav junk).
  c. Search terms: "tb8788p1_64_wifi_k419 firmware", "tb8788p1_64_bsp firmware",
     "P12W firmware", "TZM11 Pro firmware", "HiPad Plus firmware".
  d. LAST RESORT reconstruction: vendor_boot = header(vendor_ramdisk table)+vendor_ramdisk+
     dtb. dtb extractable from boot_a (unpack_bootimg). vendor_ramdisk pieces exist under vendor_a
     but rebuilding a correct first-stage vendor ramdisk is expert-level; prefer donors.
Step 2 — VERIFY donor: unpack_bootimg on donor vendor_boot; compare dtb against boot_a's dtb;
  kernel release strings must both be k419 family.
Step 3 — WRITE via mtkclient (fresh window, listen-first):
  mtk w vendor_boot_a donor_vendor_boot.img --preloader firmware/preloader_gfh.bin
  Optionally also write vendor_boot_b + restore B-slot copies from A (boot,vbmeta set) later.
Step 4 — BOOT TEST. Expected outcomes:
  - Best: GSI(system_a)+stock(vendor_a) boots to setup wizard. (GSI choice was user's; unknown quality.)
  - If GSI crashes differently: recovery still works; iterate (different GSI, or restore stock system).
Step 5 — OPTIONAL stock restore: need stock system_a (~3GB) from twin ROM; write into super via
  lpmake/lpadd rebuild or direct fastbootd. Only if user prefers stock over working GSI.
NEVER touch: nvram/nvdata/nvcfg/proinfo/protect*/seccfg/para/expdb (IMEI/security data, backed up).

## 8. Scripts in project root (all idempotent, all log to logs/)
- auto_dump.sh      v2 freshness-aware watcher (plstage+memread dump). Superseded but works.
- test_preloader.sh watcher that ran printgpt test (superseded).
- backup_all.sh     one-window 43-partition backup (COMPLETED SUCCESSFULLY).
- read_super.sh     one-window misc+super read (COMPLETED; super done, misc doesn't exist).
Usage pattern: launch with setsid BEFORE replug: `setsid sh -c './script.sh' &` then replug.

## 9. Key file inventory
- firmware/preloader_gfh.bin     THE KEY: device's own preloader (284724B) for --preloader flag
- firmware/preloader_ram.bin     raw 768KB SRAM dump (superseded by gfh extract)
- firmware/preloader_tb8788p1_64_wifi_k419.bin  copy named after original (if present)
- firmware/vendor_a.img          extracted stock vendor ext4 (602MB)
- firmware/system_b.img          extracted stock system_other ext4 (93MB)
- firmware/vendor_a_build.prop   stock vendor props
- firmware/vbmeta_disabled*.img  older generated vbmeta attempts (not needed now)
- backup/*.bin + backup/super.bin  FULL backup (KEEP SAFE - includes nvram/IMEI data!)
- logs/printgpt_preloader.log    full live GPT table text
- logs/super_read.log            super read transcript
- logs/backup_run.log            bulk backup transcript
- notes/device-facts.md          chronological findings journal (older, some early claims superseded
                                 - e.g., "BROM unreachable" was wrong, section 2 above is truth)

## 10. Device identity quick reference
- Model Cwowdefu P12W, ASIN X003RJF9TJ, serial P11WAMZ230800161
- Build 12/SP1A.210812.016/20230818SMR2 (secpatch 2023-08-18 device-side, vendor prop says 2023-07-05)
- USB modes seen: 0e8d:2000 preloader | 0e8d:20ff GSI-halfboot ("GMS on ARM64") | 18d1:d001 recovery
  | 0e8d:0003 BROM (reachable via 3-button hold recipe)
- adb unauthorized in recovery, no RSA prompt -> adb useless.
- Laptop internal BT is 0e8d:e616 - ignore it in USB scans.

## 11. Repairs performed (chronological)
1. 19:04 vendor_boot_a WRITE: work/vendor_boot_rebuilt.img (mkbootimg --header_version 4
   --vendor_ramdisk work/vendor_ramdisk.cpio.gz = fstab.mt6771+fstab.mt8788 at / and
   /first_stage_ramdisk/ + lib/modules from stock vendor_a; --dtb from boot_a's own dtb;
   --vendor_cmdline "" --pagesize 4096). Verified by read-back cmp.
2. 19:38 system_a GSI WRITE #1: `mtk wo 0x3C100000 0x90B3A000 firmware/gsi_a12_arm64ab.img`
   (phhusson v402 A12 arm64-ab gogapps, raw ext4). Verified start+tail read-backs.
   RESULT: stuck on static logo, no USB enumeration, no adb.
3. 21:06 boot_a WRITE: work/bootmod/boot_adb.img = stock boot_a repacked with ramdisk
   default.prop edits: ro.secure=0, ro.adb.secure=0, ro.debuggable=1,
   persist.sys.usb.config=adb. Write reported OK ("sector 122112 count 16384") but
   READ-BACK VERIFY INCOMPLETE at handoff (device left DA mid-read). RE-VERIFY FIRST.
   NOTE: mtk w needs exact name "boot_a" ("boot" -> "Couldn't detect partition").
4. 20:52 system_a GSI WRITE #2 via FASTBOOTD: `fastboot flash system firmware/gsi_td_arm64ab.img`
   (TrebleDroid ci-20250415 A14 arm64-ab vanilla; 8 sparse chunks OKAY).
   RESULT: also fails -> recovery. USB shows 18d1:d001 during failure state.
5. fastboot experiments: `fastboot -w` fake-completes in 3s (LK lies); explicit
   `fastboot erase metadata` + `fastboot erase userdata` DID run (ext4 prompt seen).
   getvar works individually: current-slot=a slot-count=2 unlocked=yes secure=no
   product=tb8788p1_64_wifi_k419 off-mode-charge=1.

## 11a. KEY EVIDENCE — expdb console analysis of a hung boot
backup/expdb_fresh2.bin, console section starts ~byte 20672950. Boot progressed through:
first stage started -> Switching root to first_stage_ramdisk -> md_udc(metadata) mount ok ->
dm-2 + dm-1 mounted (super logicals) -> [benign] DM_DEV_STATUS warnings for system_ext_a/product_a
-> SELinux policy COMPILED ok -> second stage started -> apexd bootstrap + VNDK apexes v30+v33
-> servicemanager -> vold -> userdata-area ext4 mounts (sdc5/6/9/10) all "mounted ... ordered data mode".
THEN record ends (ring wrap). cgroup2 "memory_recursiveprot" unknown-option warning seen (kernel 4.19)
but init continued past it. => Hang AFTER vold: candidates = FBE key setup on freshly erased
userdata/metadata, zygote/system_server crash-loop (silent to console), or display/HWC deadlock.
NOTE: ramoops DRAM capture via preloader memread is IMPOSSIBLE (DRAM retrained on every session).

## 12. Dead ends (do not retry)
- ramoops via mtkclient memread of DRAM 0x54410000: any preloader session re-trains DRAM ->
  buffer reads back as garbage. Only reachable from a booted OS (no adb available).
- expdb has no panic records for this failure mode (userspace loop; kernel healthy).
- Cwowdefu/TZM11/ZPD1202 public full-ROM hunt: nothing downloadable found so far.
  TWRP trees (Tonyha7/Jorfei8/pola125) hold only dtbo/kernel/dtb - no vendor_boot images.

## 13. Diagnostic ladder for next agent
0. VERIFY boot_a contains work/bootmod/boot_adb.img (section 11 item 3). Rewrite if needed.
1. Power on WITH USB to PC. Watch `adb devices` every few seconds for ~5 min.
   - If adb appears: `adb shell` should be ROOT (ro.debuggable=1). Get: logcat -b all,
     dmesg, getprop, ls /data. This answers EVERYTHING.
   - If "unauthorized": our props not live in that boot environment — investigate which
     ramdisk actually booted (recovery may use different prop source).
2. `fastboot reboot fastboot` sanity check (fastbootd worked before; if it still works,
   userspace fundamentally OK -> display/HWC theory strengthens).
3. Try AndyYan LineageOS GSI (SourceForge, arm64_ab, most proven on MTK tablets) via
   fastbootd flash system.
4. FBE angle: after erase userdata+metadata was done, first boot must CREATE keys.
   If logcat shows vold/keymaster deadlock, consider pre-populating metadata or trying
   a GSI with `--no-fbe` style config... (research needed).
5. Slot-B insurance: copy A-slot images into B partitions so LK can never fall to blank B.
6. Stock restore remains impossible without finding twin ROM (tb8788p1_64_wifi_k419 /
   MUSTMAX TZM11 Pro / ZYB ZPD1202 / Chuwi HiPad Plus full firmware).

