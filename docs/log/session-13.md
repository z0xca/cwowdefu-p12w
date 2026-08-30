# Log — session 13 (2026-08-29): SOLVED. The tablet boots.

**Validity: HIGH, ONE CORRECTION.** The root cause here is correct and final. Its retirement of
"the TEE is broken" was **premature** — session 14 reinstated it, because a service being `running`
is not the same as a service having registered with hwservicemanager. See
[../04-findings.md](../04-findings.md) §4. Everything else stands. This file is the narrative,
including the wrong turns, which cost more time than the fixes.

---

## Outcome

Cold boot to launcher in 45-80 s, unattended, surviving reboot. `adb root` shell. Display upright,
touch correct, Home button working. Recents absent (wrong GSI variant — see below).

## Part 1 — walking the boot forward (marker technique)

One flash per hypothesis, using the `/metadata` marker technique
([../03-observability.md](../03-observability.md)).

1. **`mount_all --late`** — corrected session 12, which had blamed
   `wait_for_prop hwservicemanager.ready`. That bisection was underdetermined: `mount_all` sits
   after the waits in the same block, and `zzz-marker.rc` only runs after vendor's *entire* block.
   Per-command markers inserted into `init.mt6771.rc` resolved it (`MARK_5c` present, `MARK_5d`
   absent).
   - Tested and rejected "it is just slow": a 20-minute boot changed nothing. Cost one boot, killed
     a whole theory.
   - Fixed by stripping `check`, `resize`, `reservedsize=128m`, `checkpoint=block` from the userdata
     line in `/vendor/etc/fstab.mt6771`. **`/data` mounted for the first time in the project.**
2. **`wait_for_prop odsign.verification.done 1`** at the head of all three
   `on zygote-start && property:ro.crypto.state=*` blocks in the GSI's `init.rc`. Bypassed by
   pre-setting the three `odsign.*` props from our vendor rc — SELinux permits init to set
   `odsign_prop`, so no GSI patch was needed. **Zygote started.**
3. **`exec_start update_verifier_nonencrypted`** — found by instrumenting the GSI's own `init.rc`
   with 15 `MARK_Z*` probes. `MARK_Z1b_unsupported` + `MARK_Z2b_past_odsign` present, `MARK_Z3b`
   absent — which also revealed `ro.crypto.state=unsupported`. Commented out.
   **Boot animation appeared — first visual change since the brick.**
4. **`adbd` came up**, authorised (not `unauthorized`) thanks to the adb_keys in
   `boot_goodkeys.img`. The GSI is `userdebug`, so `adb root` gave a root shell and the blind phase
   ended.

## Part 2 — root cause, found in ~15 minutes once adb worked

`kill -3` on system_server:

```
IVold$Stub$Proxy.setListener(IVold.java:1615)
StorageManagerService.connectVold(StorageManagerService.java:1991)
```

`debuggerd -b` on vold: every binder thread in `NonPI::MutexLockWithTimeout`, main thread in:

```
vold::cp_needsCheckpoint() -> getServiceInternal<IBootControl>() -> Waiter::wait()   [forever]
```

logcat named the reason:

```
avc: denied { read } for name="fstab.mt8788" ... tcontext=u:object_r:unlabeled:s0
E android.hardware.boot@1.2-service: failed to read default fstab
E android.hardware.boot@1.2-mtkimpl: Could not initialize BootControl module
```

**`/vendor/etc/fstab.mt8788` had no `security.selinux` xattr** — dropped by `debugfs write` during
session 6's FBE strip, seven sessions earlier. The base image `work/vendor_a_nofbe.img` had **both**
fstabs unlabeled; this session had incidentally re-labelled `mt6771` and never touched `mt8788`.

One `chcon` fixed it live: HAL respawned, registered, vold unblocked, system_server finished,
launcher appeared. No reflash, no reboot.

## Part 3 — the orientation saga (four flashes, one line)

**The symptom was reported as "touch is mirrored", and I took it at face value. The display was
upside down the whole time; touch was always correct.** Every deduction inherited that inverted
premise:

- Chased `wm user-rotation`, which crashed SurfaceFlinger — which did lead to the useful `gles`
  discovery (Part 4).
- Chased MTK's `tpd_calmat` driver calibration matrix, and **misread a coordinate distribution as
  proof it worked**: the parse used awk field `$4`; the value is `$3`, so the "decodes" printed 0
  and a later median looked like a successful flip.
- Flashed `ORIENTATION_0` **and** `debug.renderengine.backend=gles` in one image. It hung the boot
  before `on boot` (static logo, 6+ min, no adbd), making `ORIENTATION_0` look guilty. Reverting to
  `vendor_odsign.img` booted in 80 s.
- **The user cut through it:** *"STOP. the UI is flipped, not the touch."* Flashing `ORIENTATION_0`
  **alone** booted normally and fixed everything.

**Lesson: establish which side of a mismatch is wrong before theorising about either.** One
question — "is the picture upside down?" — would have replaced several hours and four flashes.

## Part 4 — SurfaceFlinger / `skiagl`, and why it mattered

Rotation attempts kept aborting SF with
`'Unable to generate SkSurface. isTextureValid:0 dataspace:142671872'` in `captureScreenCommon`.
Switching `debug.renderengine.backend` to `gles` fixed it.

This looked cosmetic until the user reported **the Home button showing the boot animation in
Chrome**. Same abort: pressing Home makes WindowManager capture a task snapshot. Under `skiagl`
that kills SF and restarts the framework. With `gles`, SurfaceFlinger ran **5 h 21 m with zero
crashes**. It also explains why `screencap` had been silently returning 0 bytes all along.

## Part 5 — recents

Square button does nothing. Not a fault: `resolve-activity` for
`com.android.launcher3/com.android.quickstep.RecentsActivity` returns **No activity found**. The
GSI is `treble_arm64_boS` — **Go edition**, model `Phh-Treble Go`, shipping `Launcher3Go` without
QuickStep. It targets <=2 GB devices; this tablet has 6 GB. Wrong variant, chosen during the
original pre-brick attempt.

## Damage done and repaired this session

**`/vendor/build.prop` destroyed.** Editing it in place with `cp` + `sed -i` on a partition that is
100% full (~1.8 MB slack, 16 free inodes) exhausted the space and left the file **0 bytes**; a
subsequent 10 KB `adb push` also failed ENOSPC. Recovered by extracting the original from
`work/vendor_odsign.img`, editing offline, and reflashing.

**Rule added:** never edit `/vendor` in place on the device. Build images offline with debugfs,
restore `security.selinux` on every file, verify with `ea_list`, then flash.

## Also done

- **Brick forensics.** `super` metadata slot 2 in `backup/super.bin` still held the pre-brick
  partition table, proving the owner ran `delete-logical-partition product_a`, recreated `system_a`
  with `create-logical-partition` (group `default`, no `readonly`), flashed a GSI, then erased
  `vendor_boot_a`/`_b` — the fatal step. See [../02-device.md](../02-device.md).
- **Confirmed `boot_a` was never Magisk-patched** (no `.backup`, no `overlay.d`, 0 string hits) and
  that `RECOVERY_AS_BOOT` is in use.
- **Restructured the docs** from a 1633-line append-only `HANDOFF.md` into `docs/` +
  `docs/log/`, verified byte-identical.

## Flash sequence this session (for reference)

| Image | Result |
|---|---|
| `vendor_nowait.img` | both waits removed — `MARK_5` still absent |
| `vendor_bisect.img` | per-command markers — pinned `mount_all --late` |
| `vendor_dataflags.img` | fstab flags stripped — **`/data` mounted** |
| `vendor_stage2.img` | expanded markers — pinned zygote-start |
| `vendor_odsign.img` | odsign bypass — **zygote started** |
| `gsi_zygotedbg.img` | GSI probes — pinned `update_verifier` |
| `gsi_nouv.img` | update_verifier removed — **boot animation, then adb** |
| `vendor_final.img` | ORIENTATION_0 + gles together — **HUNG, reverted** |
| `vendor_odsign.img` | revert — booted in 80 s |
| `vendor_or0.img` | ORIENTATION_0 alone — **display fixed** |
| `vendor_gles.img` | built, **not yet flashed** — makes `gles` permanent |

---

# Part 6 — the LineageOS attempt (2026-08-30, continued)

## GSI candidates measured (all inspected offline with debugfs, device untouched)

| Image | Size | VNDK apex | Free space inside | Recents |
|---|---|---|---|---|
| phh A12 `boS` (was running) | 2,427,691,008 | `com.android.vndk.current` = **v31** | — | **no** (Launcher3Go) |
| LOS 20 `arm64_bvS` (A13) | 2,244,476,928 | `current` = v33 only | 33.7 MB | TrebuchetQuickStep |
| LOS 21 `arm64_bvS` (A14) | 2,438,336,512 | **none at all** | 33.7 MB | TrebuchetQuickStep |
| **LOS 21 `arm64_bvS-vndklite`** | **2,285,854,720** | **none at all** | **526 MB** | TrebuchetQuickStep |

**No GSI above Android 12 ships a v31 snapshot.** The A12 phh image only works because *its own*
"current" VNDK happens to be v31.

## The VNDK APEX transplant idea — mechanically sound, untested

`com.android.vndk.current.apex` extracted from `work/gsi_nouv.img` is **42,554,439 B** and
**self-contained**:

- `apex_manifest.pb` declares the name **`com.android.vndk.v31`** (not "current") — so apexd would
  mount it at `/apex/com.android.vndk.v31` regardless of the filename.
- Payload carries its own `/etc/{llndk,vndkcore,vndkprivate,vndkproduct,vndksp}.libraries.31.txt`
  **and** 90 frozen A12 libraries in `/lib64`.
- Label `u:object_r:system_file:s0` (26 B).
- Neither image has `/system/etc/security/apex` key entries, so pre-installed APEXes are trusted
  implicitly (and AVB is off anyway).

**vndklite is the right transplant target**: 526 MB free, no resize needed, and it fits `system_a`
with 135 MB spare.

## Image-surgery findings (cost a scratch image)

- The LOS images have **no `resize_inode`** feature, so `resize2fs` **cannot grow** them
  ("A block group is missing an inode table"). `tune2fs -O resize_inode` returns
  "not supported".
- **`e2fsck -fy` after an aborted resize DESTROYS the filesystem** — a test copy came back as
  `11/8816 files, 603/592698 blocks`, i.e. empty. Never run `-fy` to "fix" a failed resize; start
  from a fresh copy.
- The LOS 21 **main** image is 2,438,336,512 B but its ext4 is only 585,884 x 4096 =
  2,399,780,864 B — the trailing **38.5 MB is the AVB/dm-verity footer**, droppable here since AVB
  is disabled. So even the "10 MB too big" image actually fits once the footer is discarded.

## Outcome

Flash of LOS 21 vndklite reached **6.2%** then died — battery depletion (see STATUS.md).
`system_a` is partially written; the tablet will not boot until a write completes.
