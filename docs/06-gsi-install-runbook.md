# 06 — Runbook: install a GSI on this tablet from zero

**Purpose:** take a Cwowdefu P12W from any state to a booting GSI, without a repeat of fourteen
sessions of discovery. Do the steps in order. Every command here ran successfully on this device.

For the reason behind each step, read [04-findings.md](04-findings.md). If you hold none of the
images yet, start at §3a, which says where each one comes from.

---

## 0. Prerequisites

| Need | Detail |
|---|---|
| Tools | `nix shell nixpkgs#mtkclient` and `nix shell nixpkgs#android-tools`. **Never install anything.** |
| The preloader | `firmware/preloader_gfh.bin` (284724 B). This is the preloader of the device itself, dumped from SRAM. **Every mtk command needs it.** To dump it again, read §3a.1. |
| Working directory | Always the project root, so that the relative paths resolve. |
| udev rule | It dies on every host reboot, because `/run` is tmpfs. It needs a human, because an agent cannot use sudo. |
| Battery | More than 4.0 V. Read it with `fastboot getvar battery-voltage`. Do not trust the on-screen percentage. |

Run the udev rule command after every host reboot:

```bash
sudo sh -c 'mkdir -p /run/udev/rules.d && echo "SUBSYSTEM==\"usb\", ATTR{idVendor}==\"0e8d\", MODE=\"0666\", TAG+=\"uaccess\"" > /run/udev/rules.d/99-mtk.rules && udevadm control --reload-rules && udevadm trigger'
ls /run/udev/rules.d/99-mtk.rules      # verify
```

---

## 1. The flash protocol

Memorize this. The full version is in [01-access.md](01-access.md).

Every flash and every read uses the same loop:

1. Power the device off and unplug it. To force it off, hold all three buttons for 15 s.
2. Start the `mtk` command. Wait until it prints that it listens.
3. Only then, plug USB in. Press no buttons.

These rules are not negotiable:

- **Listen first.** If the device enumerates before `mtk` starts, the DA commands exit at once.
- **A good run has zero handshake failures.** After mtkclient retries and wedges, it never recovers.
  Kill it with `pkill -f 'mtkclien[t]'`, power the device off, and start again.
- **Never hold Power during a write.** The PMIC powers the device off after 10-15 s and corrupts the
  write.
- **USB power alone boots charging mode, not Android.** To boot Android, remove the cable, press
  Power, and attach USB about 30 s after the logo appears.

```bash
timeout 420 nix shell nixpkgs#mtkclient --command sh -c \
  'mtk <cmd> --preloader firmware/preloader_gfh.bin'
```

The wrapper scripts `./scripts/mtk-read.sh` and `./scripts/mtk-write.sh` handle the listen-first
window for you.

---

## 2. Raw offsets (verified)

| Region | Offset | Length |
|---|---|---|
| `para` (BCB) | `0x108000` | `0x80000` |
| `md_udc` (**the real `/metadata`**) | `0x7688000` | `0x169a000` |
| `super` metadata | `0x3c000000` | `0x800000` |
| `system_a` (in super) | `0x3c100000` | `0x90b3a000` |
| `vendor_a` (in super) | `0x111400000` | `0x25A15000` |

`vendor_a` and `system_a` are **logical** partitions inside `super`, and they map as `dm-1` and
`dm-0`. A write at these offsets writes into `super`, where the mapper points.

> **CAUTION: Never write `nvram`, `nvdata`, `nvcfg`, `proinfo`, `protect*`, `seccfg` or `otp`.**
> They hold per-unit calibration data that nothing can regenerate.

---

## 3. Choose a GSI — the five hard constraints

| Constraint | Requirement | Why |
|---|---|---|
| Architecture | **arm64** and **A/B** (the `b` prefix) | The device is arm64 A/B with dynamic partitions. |
| Variant | **Not the Go variant** (the `o` letter) | The Go edition ships `Launcher3Go`, which has no QuickStep, so the recents button does nothing. Use vanilla (`v`) or gapps (`g`). |
| Filesystem | **EXT4, not EROFS** | EROFS needs kernel 5.4 or later, and this device runs 4.19.191. |
| Android version | **13 or lower** | On Android 14 the keymaster HAL failed to register, keystore2 had no KeyMint, and system_server crash-looped. The cause is not fully established. See [04-findings.md](04-findings.md) §4. |
| Build | the **main** build, not `-vndklite` | The vndklite variant ships no `com.android.runtime.apex`, so init cannot find linkerconfig. It bootloops at once. |

**VNDK is not a constraint, although `ro.vndk.version=31` suggests otherwise.** An earlier session
concluded that a GSI without a VNDK v31 APEX cannot work here. That conclusion was **wrong**.
Android 14 booted to a working framework with no VNDK APEX at all, and it served 54 HALs. Do not
reject a candidate image on VNDK grounds.

**Size:** `system_a` is `0x90b3a000`, which is 2427691008 B. A larger image **cannot** be
raw-written. It needs the fastbootd route in §6b, which can grow the logical partition. `super` has
about 3.3 GB free.

**Where to download.** The image that runs on this tablet is the `lineage-20-td` build by AndyYan,
from <https://sourceforge.net/projects/andyyan-gsi/files/lineage-20-td/>:

```
lineage-20.0-20251021-UNOFFICIAL-arm64_bvS.img.gz
997826819 B compressed  ->  2244476928 B raw
```

The `-td` suffix marks the full TrebleDroid patchset, which suits legacy devices better than the
"light" builds. Read the letters in `arm64_bvS` as A/B (`b`), vanilla (`v`) and phh SuperUser
(`S`). Two other GSI sources exist: the releases by phh, and the AOSP generic builds. Both work, if they
meet the five constraints above.

**Decompression.** GSIs ship as `.xz`, `.gz` or `.7z`, and sometimes they are sparse:

```bash
xz -d gsi.img.xz                                  # or gzip -d / 7z x
file gsi.img                                      # if it says "Android sparse image":
simg2img gsi.img gsi.raw.img
```

---

## 3a. Where each artifact comes from

Sections 4 to 6 assume that you already hold these files. If you start with nothing, build or
obtain them in this order. Every step below was verified against the artifacts on disk.

| Artifact | Source |
|---|---|
| `firmware/preloader_gfh.bin` | Dumped from the SRAM of this device (§3a.1). **Get this first. Nothing else works without it.** |
| `work/vendor_a_nofbe.img` | The stock vendor partition, read off the device, then edited (§3a.2) |
| `work/vendor_boot_noavb.img` | Rebuilt from parts of this device (§3a.3) |
| `work/bootmod/boot_goodkeys.img` | The stock `boot_a`, repacked with an `adb_keys` file (§3a.4) |
| The GSI | Downloaded. See §3. |

### 3a.1 The preloader — dump it from SRAM

Automatic preloader matching works on eMMC only, so it never works on this UFS device. Every `mtk`
command needs the preloader of this device. Extract it once, and keep it forever.

```bash
mtk plstage                                            # loads the stage2 payload into SRAM
stage2 memread 0x200000 786432 --filename firmware/preloader_ram.bin
```

The `stage2` binary sits in the `bin` directory of the mtkclient package. The read takes about 13 s
for 768 KB.

The 768 KB dump is not the preloader. The preloader begins at the GFH header inside it:

```bash
# 1. find the GFH magic: 4d 4d 4d 01 38 00 00 00      (it is at 0xf10 on this device, not at 0)
# 2. read a u32 little-endian length at GFH+0x20      (284724 on this device)
# 3. carve GFH .. GFH+length into firmware/preloader_gfh.bin
```

To verify the result, use these three tests:

```bash
wc -c < firmware/preloader_gfh.bin                     # 284724
strings firmware/preloader_gfh.bin | grep MTK_BLOADER_INFO
strings firmware/preloader_gfh.bin | grep 'preloader_.*\.bin'   # preloader_tb8788p1_64_wifi_k419.bin
mtk printgpt --preloader firmware/preloader_gfh.bin    # prints the GPT = full flash access
```

This procedure is reproducible. A carve of `preloader_ram.bin` at offset `0xf10` for 284724 bytes
is byte-identical to `firmware/preloader_gfh.bin`, and `MTK_BLOADER_INFO` sits at offset 278644.

### 3a.2 The base vendor image — read it off the device

`vendor_a` survived the brick untouched, so the device itself is the source. Read the vendor region
out of `super` and treat that as the base:

```bash
./scripts/mtk-read.sh 0x111400000 0x25A15000 firmware/vendor_a.img
e2fsck -fn firmware/vendor_a.img                       # must be clean
wc -c < firmware/vendor_a.img                          # 631328768
```

The full-flash backup in §11 also contains it. Carve `backup_full/parts/super.bin` at offset
3577741312 for 631328768 bytes, which is `0x111400000 - 0x3c000000`.

From that base, apply the two changes in §4a. The historical `vendor_a_nofbe.img` also strips FBE
from the userdata fstab line. That change is probably unnecessary now — see
[04-findings.md](04-findings.md) §10.

### 3a.3 vendor_boot — rebuild it, because no donor exists

The original brick ran `fastboot erase vendor_boot_a` and `fastboot erase vendor_boot_b`, so both
slots were empty. No donor image exists: the TWRP trees for this board hold only dtbo, kernel and
dtb files. Build it from parts of this device instead.

Take the DTB from `boot_a`, which is the same DTB the vendor_boot needs:

```bash
unpack_bootimg --boot_img backup_full/parts/boot_a.bin --out bootparts
```

Build a vendor ramdisk that holds both fstab files at the root **and** under
`/first_stage_ramdisk/`, plus `lib/modules` taken from the stock vendor partition. Then pack it:

```bash
mkbootimg --header_version 4   --vendor_ramdisk work/vendor_ramdisk.cpio.gz   --dtb bootparts/dtb   --vendor_cmdline "" --pagesize 4096   --vendor_boot work/vendor_boot_rebuilt.img
```

> **CAUTION: A plain cpio repack does not carry the SELinux xattrs of the ramdisk.** This is the
> same class of error as the `debugfs write` bug in §4b. It produced a recovery shell that cannot
> start a subprocess.

The flashed `vendor_boot_noavb.img` is that image with two more edits. The `product`
`first_stage_mount` entry is deleted, and the `system` line loses `avb=vbmeta_system` and
`avb_keys=`.

To verify a rebuilt image, unpack it and compare it against `boot_a`:

```bash
unpack_bootimg --boot_img work/vendor_boot_noavb.img --out vb
cmp vb/dtb bootparts/dtb        # the two DTBs must be identical
```

On the working image this holds. Both DTBs are 119773 bytes and byte-identical, the page size is
0x1000, the product name is `tb8788p1`, and the vendor ramdisk is 2145006 bytes.

### 3a.4 boot_a — add adb_keys so the first boot is debuggable

The stock `boot_a` is intact in the backup. Repack its ramdisk with one extra file at the root,
named `adb_keys`, holding the public key of your host. That key is in `~/.android/adbkey.pub`.

The GSI is a userdebug build, so with `adb_keys` in place the device authorizes the host
automatically. `adb devices` then shows `device`, not `unauthorized`. This is what ended the blind
phase of this project.

Do **not** add `force_normal_boot` to the command line. The working image has none.

To verify the result:

```bash
unpack_bootimg --boot_img work/bootmod/boot_goodkeys.img --out bg
# gunzip bg/ramdisk and confirm a cpio entry named exactly "adb_keys"
```

The working image passes: the ramdisk holds an `adb_keys` entry among 462 entries, and
`force_normal_boot` appears 0 times.

> **Note:** Editing `default.prop` for `ro.secure`, `ro.adb.secure`, `ro.debuggable` or
> `persist.sys.usb.config` achieves nothing. The GSI already sets all of them, and adbd starts from
> `on boot`. See [05-eliminated.md](05-eliminated.md).

---

## 4. Prepare the vendor image

This is the critical part. Start from a known-good vendor image. The current best is
`work/vendor_or0.img`.

### 4a. The two changes that matter

| Change | Why |
|---|---|
| `/etc/fstab.mt8788` and `/etc/fstab.mt6771` must have `security.selinux = u:object_r:vendor_configs_file:s0` | **This is the twelve-session bug.** An unlabeled fstab stops the boot_control HAL. That HAL hangs vold, vold parks system_server, and the boot animation loops. |
| `/build.prop` must have `ro.surface_flinger.primary_display_orientation=ORIENTATION_0` | Without it, the whole UI is upside down. |

**Only two changes are necessary.** A third change, `debug.renderengine.backend=gles`, was necessary
on the phh Android 12 GSI. There, the default `skiagl` backend aborted SurfaceFlinger on every
screen capture, so the Home button restarted the UI and `screencap` returned 0 bytes. **LineageOS 20
does not need it.** LineageOS 20 runs `skiagl` with valid captures and no SurfaceFlinger restarts.
Add the property only if you reproduce the abort.

### 4b. Edit an image offline — the only safe method

> **CAUTION: Never edit `/vendor` on the running device.** The partition is 100% full, with about
> 1.8 MB of slack and 15 free inodes. One `sed -i` command truncated `build.prop` to 0 bytes.

> **CAUTION: `debugfs write` deletes SELinux labels without a warning.** Restore the label on every
> file that you touch.

```bash
IMG=work/vendor_new.img
cp work/vendor_or0.img $IMG

# read the file's OWN label before you overwrite it. Do not guess the value.
debugfs -R "ea_get -f /tmp/lbl.bin /build.prop security.selinux" $IMG

# edit the file offline
debugfs -R "dump /build.prop /tmp/bp" $IMG
sed -i 's|^ro.surface_flinger.primary_display_orientation=.*|ro.surface_flinger.primary_display_orientation=ORIENTATION_0|' /tmp/bp

# write it back, and restore EVERYTHING
debugfs -w -R "rm /build.prop" $IMG
debugfs -w -R "write /tmp/bp /build.prop" $IMG
debugfs -w -R "sif /build.prop mode 0100644" $IMG
debugfs -w -R "sif /build.prop uid 0" $IMG
debugfs -w -R "sif /build.prop gid 0" $IMG
debugfs -w -R "ea_set -f /tmp/lbl.bin /build.prop security.selinux" $IMG
```

Known label values. Each byte count includes the trailing NUL:

| Path | Label | Bytes |
|---|---|---|
| `/build.prop` | `u:object_r:vendor_file:s0` | 26 |
| `/etc/*` (fstab, init rc) | `u:object_r:vendor_configs_file:s0` | 34 |

The file `work/vlabel.bin` holds the `vendor_configs_file` value for reuse.

### 4c. Verify before you flash — always

```bash
debugfs -R "dump /build.prop /tmp/chk" $IMG && cmp /tmp/chk /tmp/bp && echo "content OK"
debugfs -R "ea_list /build.prop"       $IMG   # must print security.selinux (26) = "..."
debugfs -R "ea_list /etc/fstab.mt8788" $IMG   # must print security.selinux (34) = "..."
debugfs -R "ea_list /etc/fstab.mt6771" $IMG
e2fsck -fn $IMG                               # must be clean
wc -c < $IMG                                  # MUST be exactly 631328768
```

On a running device, audit for missed labels:

```bash
adb shell 'ls -RZ /vendor | grep -i unlabeled'    # must return nothing
```

---

## 5. Flash vendor

```bash
mtk wo 0x111400000 0x25A15000 work/vendor_new.img --preloader firmware/preloader_gfh.bin
```

This takes about 60 s at about 11 MB/s. Verify that the log ends with
`Wrote ... with length 0x25a15000` and shows `errors: 0`.

---

## 6. Flash the GSI

### 6a. If the image fits (2427691008 B or less), use a raw write

```bash
mtk wo 0x3c100000 0x90b3a000 <gsi.img> --preloader firmware/preloader_gfh.bin
```

This takes about 4 min for 2.4 GB. **Do not touch anything while it runs.**

### 6b. If the image is larger, use fastbootd

fastbootd resizes the logical partition. A raw write cannot work, because the partition must grow
first.

```
force off -> VolUp+Power -> MTK text boot menu (VolUp cycles, VolDown selects) -> Fastboot Mode
fastboot reboot fastboot        # enters fastbootd (18d1:4ee0)
fastboot getvar is-userspace    # must say yes
fastboot flash system <gsi.img> # fastbootd resizes system_a automatically
```

`system_a` sits in group `default` with no size cap, and `super` has about 3.3 GB free, so growth is
possible. `vendor_a` lives far away at the top of `super`, and this does not disturb it.

---

## 7. Boot and verify

> **CAUTION: Wipe `/data` from recovery whenever you change the GSI major version.** Different
> signing keys and different settings-database schema versions both make a stale `/data` fatal. A
> move from LineageOS 21 back to LineageOS 20 crash-looped with
> `Can't downgrade database from version 20 to 19` until `/data` was wiped. Root adb cannot correct
> this surgically, because LineageOS gates root adb behind a Developer Options toggle that lives in
> `/data`.

```
cable OUT -> press Power -> wait for the logo -> plug USB in about 30 s later -> hands off
```

The first boot after a GSI change can take several minutes. Then run these commands:

```bash
adb devices                     # expect "device", not "unauthorized"
adb root                        # userdebug GSIs allow this
adb shell getprop sys.boot_completed          # expect 1
adb shell getprop ro.build.flavor
adb shell 'ls -Z /vendor/etc/fstab.mt8788'    # must NOT say unlabeled
adb shell 'dumpsys window | grep mCurrentFocus'
adb shell lshal | grep boot                   # IBootControl must be registered
```

A healthy boot reaches the launcher in about 110 s on LineageOS 20. The retired phh Android 12 image
took 45-80 s.

---

## 8. If it does not boot — diagnosis order

1. **Is there any USB enumeration?** No enumeration means a stall before `on boot`. Use the marker
   technique in [03-observability.md](03-observability.md), which needs no adb.
2. **If adb works, this is fast:**
   - `adb logcat -d -b all | grep 'avc: denied'` — look for `tcontext=u:object_r:unlabeled:s0`
   - `adb logcat -d -b crash` — aborts and tombstones
   - `kill -3 <system_server>`, then read `/data/anr/trace_00` — this names the blocked call
   - `debuggerd -b <pid>` on any hung native process. Read all threads.
3. **Roll back.** Reflash the last known-good pair for Android 12:
   - vendor: `work/vendor_or0.img` to `0x111400000`
   - system: `work/gsi_nouv.img` to `0x3c100000`

### Known failure signatures

| Symptom | Cause |
|---|---|
| A static logo forever, no USB, no reboot | Init parked on a `wait_for_prop` or `exec_start` that has no timeout, or the unlabeled-fstab chain. |
| The boot animation loops forever, and `sys.boot_completed` never reaches 1 | vold blocks and waits for a HAL. Read `lshal` and the AVC denials. |
| system_server crash-loops with `KEYMINT_NOT_CONFIGURED` | The GSI is Android 14 or later. No Android 14 build has booted here yet. See [04-findings.md](04-findings.md) §4. |
| The Home button restarts the UI | The `skiagl` RenderEngine aborts on a task-snapshot capture. This happens on the phh Android 12 GSI only. Set `debug.renderengine.backend=gles`. |
| The recents button does nothing | The GSI is a Go edition, with `Launcher3Go` and no QuickStep. Use a non-Go variant. |
| Everything is upside down | Set `primary_display_orientation` to `ORIENTATION_0`. |

---

## 9. Working reference state

| Partition | Image | Offset |
|---|---|---|
| `vendor` | `work/vendor_nodeepbuf.img`, or `work/vendor_or0.img`, which differs only in the audio policy | `0x111400000` |
| `system_a` | `downloads/lineage-20.0-20251021-UNOFFICIAL-arm64_bvS.img`, **unmodified** | `0x3c100000` |
| `boot_a` | `work/bootmod/boot_goodkeys.img` | with `mtk w boot_a` |
| `vendor_boot_a` | `work/vendor_boot_noavb.img` | with `mtk w vendor_boot_a` |

This state boots to the launcher unattended in about 110 s, it survives a reboot, and it produces
zero system_server crashes.

**The system image needs no patching at all.** Every system-side patch in this project compensated
for the unlabeled fstab. With a correct `vendor`, a stock GSI boots as shipped.

The previous known-good state is the rollback target: `work/gsi_nouv.img` (phh Android 12) with
`work/vendor_or0.img`.

### Legacy patches present in these images

These patches come from the debugging era. They are probably unnecessary now that the label bug is
fixed, but nobody has tested that. Do not strip them casually. Revert one at a time, and reboot
after each one:

- vendor: FBE stripped from the userdata fstab line. `check`, `resize`, `reservedsize` and
  `checkpoint=block` removed. `wait_for_prop hwservicemanager.ready` and
  `exec_start wait_for_keymaster` commented out. The `odsign.*` properties pre-set. The marker rc
  file and the `MARK_5*` probes.
- system: **none.** The flashed GSI is unmodified. The sepolicy patch, the commented-out
  `update_verifier_nonencrypted` and the `MARK_Z*` probes exist only in the Android 12 rollback
  image `work/gsi_nouv.img`.

---

## 10. The four rules this project paid for

1. **`debugfs write` deletes SELinux labels.** Restore them with `ea_set -f`, and verify them with
   `ea_list`.
2. **Never edit `/vendor` in place.** It is 100% full, and `sed -i` will destroy the file.
3. **One change per flash.** Two changes at once hung a boot and cost four flashes to untangle.
4. **Find which side of a mismatch is wrong before you build a theory.** "Touch is mirrored" was
   really "the display is upside down", and the wrong premise cost hours.

---

## 11. Full device backup and restore

### The backup, taken 2026-08-29 in session 13, verified

> **CAUTION: Do not use the old `backup/` directory.** The bulk backup script that produced it
> (since deleted) used a comma-separated `mtk r` list. That list pulled a uniform 8,388,608 B from
> the start of each partition, regardless of length. Most files are truncated, and some hold the
> data of the next partition.

The correct method is one contiguous read, which cannot truncate:

```bash
mtk ro 0x0 0x1bc000000 backup_full/flash_0_to_userdata.bin --preloader firmware/preloader_gfh.bin
./scripts/carve-backup.sh   # splits the blob into backup_full/parts/<name>.bin using the GPT
```

`0x1bc000000` is 7449083904 B, which is where `userdata` begins. Therefore the blob holds
**everything except `userdata`, `otp` and `flashinfo`**. The read takes about 4 min at about
30 MB/s. The blob contains:

- the GPT
- both slots of `boot`, `vendor_boot`, `lk`, `tee` and `dtbo`
- every vbmeta partition
- all of `super`
- the irreplaceable `nvram`, `nvdata`, `nvcfg`, `proinfo`, `protect1`, `protect2` and `seccfg`

### Verification performed

- 49 partitions were carved, and every one matched its exact GPT length.
- The vendor region extracted from the `super` of the backup is **byte-identical to
  `work/vendor_or0.img`**, with `ORIENTATION_0` and the correct `fstab.mt8788` label. Therefore the
  backup captured the known-good working state.
- Every security partition holds real data. `proinfo` holds the serial `P11WAMZ230800161`. `sec1` is
  legitimately all-zero on this device.
- `backup_full/MD5SUMS` holds checksums for the blob and for all 49 partitions.

### Restore

**One partition.** This is preferred, because it has the smallest blast radius:

```bash
mtk w <name> backup_full/parts/<name>.bin --preloader firmware/preloader_gfh.bin
```

**By offset**, if the tool does not accept the name. Take the offset and the length from
`logs/printgpt_preloader.log`:

```bash
mtk wo <offset> <length> backup_full/parts/<name>.bin --preloader firmware/preloader_gfh.bin
```

**Vendor only.** This is the most likely need:

```bash
mtk wo 0x111400000 0x25A15000 work/vendor_or0.img --preloader firmware/preloader_gfh.bin
```

**The whole pre-userdata region.** This restores the GPT, all firmware and `super` in one write:

```bash
mtk wo 0x0 0x1bc000000 backup_full/flash_0_to_userdata.bin --preloader firmware/preloader_gfh.bin
```

> **Note:** A write of the whole blob also rewrites `para`, `expdb`, `metadata` and `md_udc`. That
> is acceptable for a recovery, but it erases the diagnostic state. Prefer a restore of individual
> partitions.

> **CAUTION: Never restore `sec1` over a device that has content there, and never write `otp`.**
