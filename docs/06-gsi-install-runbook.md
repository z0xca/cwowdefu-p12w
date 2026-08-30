# 06 — Runbook: installing a GSI on this tablet from zero

**Purpose:** everything needed to take a Cwowdefu P12W from any state to a booting GSI, without
rediscovering thirteen sessions of findings. Follow in order. Every command here was executed
successfully on this device.

Background for *why* each step exists: [04-findings.md](04-findings.md).

---

## 0. Prerequisites

| Need | Detail |
|---|---|
| Tools | `nix shell nixpkgs#mtkclient` and `nixpkgs#android-tools`. **Never install anything.** |
| The preloader | `firmware/preloader_gfh.bin` (284724 B) — the device's own, dumped from SRAM. **Irreplaceable. Every mtk command needs it.** |
| Working dir | Always run with cwd = project root (`hwparam.json` lives there). |
| udev rule | Dies on every laptop reboot (`/run` is tmpfs). Needs a human — an agent cannot sudo. |
| Battery | >4.0 V. Check with `fastboot getvar battery-voltage`; do not trust the on-screen %. |

```bash
# udev rule — re-run after every laptop reboot
sudo sh -c 'mkdir -p /run/udev/rules.d && echo "SUBSYSTEM==\"usb\", ATTR{idVendor}==\"0e8d\", MODE=\"0666\", TAG+=\"uaccess\"" > /run/udev/rules.d/99-mtk.rules && udevadm control --reload-rules && udevadm trigger'
ls /run/udev/rules.d/99-mtk.rules      # verify
```

---

## 1. The flash protocol (memorise — see [01-access.md](01-access.md))

Every flash/read follows the same loop:

1. Device **off and unplugged**. Force off = hold **all three** buttons 15 s.
2. Start the `mtk` command and **wait until it prints that it is listening**.
3. Only then plug USB in, **pressing no buttons**.

Non-negotiable rules:

- **Listen-first.** If the device enumerates before `mtk` starts, DA commands exit immediately.
- **A good run has ZERO handshake failures.** Once it retries and wedges it never recovers — kill
  it (`pkill -f 'mtkclien[t]'`), power the device off, start fresh.
- **Never hold Power during a write.** The PMIC long-presses off at 10-15 s and corrupts the write.
- **Plugging USB into a powered-off tablet boots charging mode, not Android.** To boot Android:
  cable **out** → press Power → attach USB ~30 s after the logo.

```bash
timeout 420 nix shell nixpkgs#mtkclient --command sh -c \
  'mtk <cmd> --preloader firmware/preloader_gfh.bin'
```

---

## 2. Raw offsets (verified)

| Region | Offset | Length |
|---|---|---|
| `para` (BCB) | `0x108000` | `0x80000` |
| `md_udc` (**the real `/metadata`**) | `0x7688000` | `0x169a000` |
| `super` metadata | `0x3c000000` | `0x800000` |
| `system_a` (in super) | `0x3c100000` | `0x90b3a000` |
| `vendor_a` (in super) | `0x111400000` | `0x25A15000` |

`vendor_a` and `system_a` are **logical** partitions inside `super`, mapped as `dm-1`/`dm-0`.
Writing at these offsets writes into `super` where the mapper points.

**Never touch:** `nvram`, `nvdata`, `nvcfg`, `proinfo`, `protect*`, `seccfg`, `otp`.

---

## 3. Choosing a GSI — the five hard constraints

| Constraint | Requirement | Why |
|---|---|---|
| Architecture | **arm64**, **A/B** (`b` prefix) | device is arm64 A/B with dynamic partitions |
| Variant | **NOT the "Go" variant** (`o`) | Go ships `Launcher3Go` with no QuickStep — the recents button does nothing. Use vanilla (`v`) or gapps (`g`). |
| Filesystem | **EXT4, not EROFS** | EROFS needs kernel >= 5.4; this device is on **4.19.191** |
| Android version | **13 or lower** | Android 14+ demands a TEE-bound lockscreen key that this TEE will not issue, and crash-loops system_server. See [04-findings.md](04-findings.md) §4. |
| Build | the **main** build, not `-vndklite` | The vndklite variant ships no `com.android.runtime.apex`, so init cannot find linkerconfig. It bootloops immediately. |

**VNDK is not a constraint, despite what `ro.vndk.version=31` suggests.** An earlier session
concluded that a GSI without a VNDK v31 APEX could not work here. That was **wrong**: Android 14
booted to a working framework with no VNDK APEX at all, serving 54 HALs. Do not reject a candidate
image on VNDK grounds.

**Size:** `system_a` is `0x90b3a000` = 2427691008 B. A larger image **cannot** be raw-written — it
needs the fastbootd route (§6b) which can grow the logical partition. `super` has ~3.3 GB free.

**Decompression** — GSIs ship as `.xz`/`.gz`/`.7z`, sometimes sparse:

```bash
xz -d gsi.img.xz                                  # or gzip -d / 7z x
file gsi.img                                      # if "Android sparse image":
simg2img gsi.img gsi.raw.img
```

---

## 4. Preparing the vendor image (the critical part)

Start from a **known-good** vendor image. Current best: `work/vendor_or0.img`.

### 4a. The two changes that matter

| Change | Why |
|---|---|
| `/etc/fstab.mt8788` + `/etc/fstab.mt6771` must have `security.selinux = u:object_r:vendor_configs_file:s0` | **THE twelve-session bug.** Unlabeled → boot_control HAL cannot read it → vold blocks forever → system_server parks → boot animation loops. |
| `/build.prop`: `ro.surface_flinger.primary_display_orientation=ORIENTATION_0` | Otherwise the whole UI is upside down. |

**Only two changes are required.** A third — `debug.renderengine.backend=gles` — was needed on the
phh Android 12 GSI, where the default `skiagl` backend aborted SurfaceFlinger on every screen
capture (the Home button restarted the UI, and `screencap` returned 0 bytes). **It is not needed on
LineageOS 20**, which runs `skiagl` with valid captures and no SurfaceFlinger restarts. Add it only
if you actually reproduce the abort.

### 4b. Editing an image offline — the ONLY safe way

**Never edit `/vendor` on the running device.** It is 100% full (~1.8 MB slack, ~15 free inodes);
a `sed -i` destroyed `build.prop` outright and left it 0 bytes.

**`debugfs write` silently destroys SELinux labels.** Restore them on every file you touch.

```bash
IMG=work/vendor_new.img
cp work/vendor_or0.img $IMG

# capture the file's OWN label before overwriting (do not guess it)
debugfs -R "ea_get -f /tmp/lbl.bin /build.prop security.selinux" $IMG

# edit offline
debugfs -R "dump /build.prop /tmp/bp" $IMG
sed -i 's|^ro.surface_flinger.primary_display_orientation=.*|ro.surface_flinger.primary_display_orientation=ORIENTATION_0|' /tmp/bp

# write back + restore EVERYTHING
debugfs -w -R "rm /build.prop" $IMG
debugfs -w -R "write /tmp/bp /build.prop" $IMG
debugfs -w -R "sif /build.prop mode 0100644" $IMG
debugfs -w -R "sif /build.prop uid 0" $IMG
debugfs -w -R "sif /build.prop gid 0" $IMG
debugfs -w -R "ea_set -f /tmp/lbl.bin /build.prop security.selinux" $IMG
```

Known label values (byte counts **include the trailing NUL**):

| Path | Label | Bytes |
|---|---|---|
| `/build.prop` | `u:object_r:vendor_file:s0` | 26 |
| `/etc/*` (fstab, init rc) | `u:object_r:vendor_configs_file:s0` | 34 |

`work/vlabel.bin` holds the `vendor_configs_file` value for reuse.

### 4c. Verify before flashing — always

```bash
debugfs -R "dump /build.prop /tmp/chk" $IMG && cmp /tmp/chk /tmp/bp && echo "content OK"
debugfs -R "ea_list /build.prop"       $IMG   # must print security.selinux (26) = "..."
debugfs -R "ea_list /etc/fstab.mt8788" $IMG   # must print security.selinux (34) = "..."
debugfs -R "ea_list /etc/fstab.mt6771" $IMG
e2fsck -fn $IMG                               # must be clean
wc -c < $IMG                                  # MUST be exactly 631328768
```

**On a running device, audit for missed labels:**

```bash
adb shell 'ls -RZ /vendor | grep -i unlabeled'    # must return nothing
```

---

## 5. Flash vendor

```bash
mtk wo 0x111400000 0x25A15000 work/vendor_new.img --preloader firmware/preloader_gfh.bin
```

~90 s at ~11 MB/s. Confirm the log ends with `Wrote ... with length 0x25a15000` and shows
`errors: 0`.

---

## 6. Flash the GSI

### 6a. If the image fits (<= 2427691008 B) — raw write

```bash
mtk wo 0x3c100000 0x90b3a000 <gsi.img> --preloader firmware/preloader_gfh.bin
```

~4 minutes for 2.4 GB. **Leave it completely alone.**

### 6b. If the image is larger — fastbootd (resizes the logical partition)

Raw writing cannot work; the partition must grow first.

```
force off -> VolUp+Power -> MTK text boot menu (VolUp cycles, VolDown selects) -> Fastboot Mode
fastboot reboot fastboot        # enters fastbootd (18d1:4ee0)
fastboot getvar is-userspace    # must say yes
fastboot flash system <gsi.img> # fastbootd resizes system_a automatically
```

`system_a` sits in group `default` with no size cap and `super` has ~3.3 GB free, so growth is
possible. `vendor_a` lives far away at the top of `super` and is not disturbed.

---

## 7. Boot and verify

> **CAUTION: wipe `/data` from recovery whenever you change GSI major version.** Different signing
> keys and different settings-database schema versions both make a stale `/data` fatal. Going from
> LineageOS 21 back to 20 crash-looped on `Can't downgrade database from version 20 to 19` until
> `/data` was wiped, and `adb root` could not fix it surgically — LineageOS gates root adb behind a
> Developer Options toggle that lives in `/data`.

```
cable OUT -> press Power -> wait for logo -> plug USB ~30 s later -> hands off
```

First boot after a GSI change can take several minutes. Then:

```bash
adb devices                     # expect "device", not "unauthorized"
adb root                        # userdebug GSIs allow this
adb shell getprop sys.boot_completed          # expect 1
adb shell getprop ro.build.flavor
adb shell 'ls -Z /vendor/etc/fstab.mt8788'    # must NOT say unlabeled
adb shell 'dumpsys window | grep mCurrentFocus'
adb shell lshal | grep boot                   # IBootControl must be registered
```

A healthy boot reaches the launcher in **45-80 s**.

---

## 8. If it does not boot — diagnosis order

1. **Is there USB at all?** No enumeration = stalled before `on boot`. Use the marker technique
   ([03-observability.md](03-observability.md)) — it needs no adb.
2. **If adb works**, this is fast:
   - `adb logcat -d -b all | grep 'avc: denied'` — look for `tcontext=u:object_r:unlabeled:s0`
   - `adb logcat -d -b crash` — aborts and tombstones
   - `kill -3 <system_server>` then read `/data/anr/trace_00` — names the exact blocked call
   - `debuggerd -b <pid>` on any hung native process; read **all** threads
3. **Roll back** — reflash the last known-good pair:
   - vendor: `work/vendor_or0.img` → `0x111400000`
   - system: `work/gsi_nouv.img` → `0x3c100000`

### Known failure signatures

| Symptom | Cause |
|---|---|
| Static logo forever, no USB, no reboot | Init parked on a no-timeout `wait_for_prop`/`exec_start`, or the unlabeled-fstab chain |
| Boot animation loops forever, `sys.boot_completed` never 1 | vold blocked waiting for a HAL — check `lshal` and AVC denials |
| Home button restarts the UI | `skiagl` RenderEngine aborting on task-snapshot capture. Seen only on the phh A12 GSI; set `debug.renderengine.backend=gles`. |
| Recents button does nothing | Go-edition GSI (`Launcher3Go`, no QuickStep). Use a non-Go variant. |
| Everything upside down | `primary_display_orientation` should be `ORIENTATION_0` |

---

## 9. Working reference state

| Partition | Image | Offset |
|---|---|---|
| `vendor` | `work/vendor_nodeepbuf.img` (or `work/vendor_or0.img` — identical but for audio policy) | `0x111400000` |
| `system_a` | `downloads/lineage-20.0-20251021-UNOFFICIAL-arm64_bvS.img`, **unmodified** | `0x3c100000` |
| `boot_a` | `work/bootmod/boot_goodkeys.img` | via `mtk w boot_a` |
| `vendor_boot_a` | `work/vendor_boot_noavb.img` | via `mtk w vendor_boot_a` |

Boots to launcher unattended in ~110 s, survives reboot, zero system_server crashes.

**The system image needs no patching at all.** Every system-side patch this project ever made was
compensating for the unlabeled fstab; with `vendor` correct, a stock GSI boots as shipped.

Previous known-good state, kept as the rollback target: `work/gsi_nouv.img` (phh Android 12) with
`work/vendor_or0.img`.

### Legacy patches present in these images

Carried from the debugging era and **believed unnecessary** now that the label bug is fixed — but
untested, so do not strip them casually. Revert **one at a time, rebooting after each**:

- vendor: FBE stripped from the userdata fstab line; `check`/`resize`/`reservedsize`/`checkpoint=block`
  removed; `wait_for_prop hwservicemanager.ready` and `exec_start wait_for_keymaster` commented out;
  `odsign.*` props pre-set; marker rc + `MARK_5*` probes.
- system: **none** — the flashed GSI is unmodified. The sepolicy patch, the commented-out
  `update_verifier_nonencrypted` and the `MARK_Z*` probes exist only in the Android 12 rollback
  image `work/gsi_nouv.img`.

---

## 10. The four rules this project paid for

1. **`debugfs write` destroys SELinux labels.** Restore with `ea_set -f`, verify with `ea_list`.
2. **Never edit `/vendor` in place** — it is 100% full; `sed -i` will destroy the file.
3. **One change per flash.** Two at once hung a boot and cost four flashes to untangle.
4. **Establish which side of a mismatch is wrong before theorising.** "Touch is mirrored" was really
   "the display is upside down"; the wrong premise cost hours.

---

## 11. Full device backup and restore

### The backup (taken 2026-08-29, session 13, verified)

**Do not use the old `backup/` directory.** The bulk backup script that produced it (since deleted)
used a comma-separated `mtk r` list, which pulled a uniform 8,388,608 B from each partition's start
regardless of length — most files are truncated and some contain the *next* partition's data.

The correct method is **one contiguous read**, which cannot truncate:

```bash
mtk ro 0x0 0x1bc000000 backup_full/flash_0_to_userdata.bin --preloader firmware/preloader_gfh.bin
./scripts/carve-backup.sh          # splits the blob into backup_full/parts/<name>.bin using the GPT
```

`0x1bc000000` = 7,449,083,904 B is where `userdata` begins, so the blob contains **everything except
`userdata`, `otp` and `flashinfo`** — GPT, both slots of boot/vendor_boot/lk/tee/dtbo, every vbmeta,
all of `super`, and the irreplaceable `nvram` / `nvdata` / `nvcfg` / `proinfo` / `protect1` /
`protect2` / `seccfg`. ~4 min at ~30 MB/s.

### Verification performed

- 49 partitions carved, **every one at its exact GPT length**.
- The vendor region extracted from the backup's `super` is **byte-identical to
  `work/vendor_or0.img`**, with `ORIENTATION_0` and the correct `fstab.mt8788` label — i.e. the
  backup captured the known-good working state.
- All security partitions contain real data (`proinfo` holds the serial `P11WAMZ230800161`).
  `sec1` is legitimately all-zero on this device.
- `backup_full/MD5SUMS` holds checksums for the blob and all 49 partitions.

### Restore

**Single partition** (preferred — smallest blast radius):

```bash
mtk w <name> backup_full/parts/<name>.bin --preloader firmware/preloader_gfh.bin
```

**By offset**, if the name is not accepted — take offset/length from
`logs/printgpt_preloader.log`:

```bash
mtk wo <offset> <length> backup_full/parts/<name>.bin --preloader firmware/preloader_gfh.bin
```

**Just the vendor** (most likely need):

```bash
mtk wo 0x111400000 0x25A15000 work/vendor_or0.img --preloader firmware/preloader_gfh.bin
```

**Whole pre-userdata region** (nuclear; restores GPT, all firmware and super in one write):

```bash
mtk wo 0x0 0x1bc000000 backup_full/flash_0_to_userdata.bin --preloader firmware/preloader_gfh.bin
```

> Writing the whole blob also rewrites `para`, `expdb`, `metadata` and `md_udc`. That is fine for a
> recovery but wipes diagnostic state. Prefer restoring individual partitions.

**Never restore** `sec1` (all-zero) over a device that has content there, and never write `otp`.
