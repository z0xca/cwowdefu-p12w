# 04 — What is actually true

**Current state, not history.** The chronological account of how each of these was found is in
[log/session-13.md](log/session-13.md). Anything that contradicts this file is out of date.

## Device state: WORKING

Boots unattended to the launcher in 45-80 s, survives reboot, `adb root` shell available.
Display upright, touch correct, `keystore2` and the TrustKernel keymaster both running,
hwcomposer compositing at ~21 fps.

GSI: `Phh/treble_arm64_boS/phhgsi_arm64_ab:12/SQ1A.220205.002/220208:userdebug/test-keys`

---

## 1. THE ROOT CAUSE — one missing SELinux xattr

`/vendor/etc/fstab.mt8788` was labelled `u:object_r:unlabeled:s0`.

Session 6's FBE strip rewrote **both** vendor fstabs with `debugfs write`, which **silently drops
extended attributes**. Verified afterwards in the base image `work/vendor_a_nofbe.img`: *both*
`fstab.mt6771` and `fstab.mt8788` had no `security.selinux` xattr at all. Session 13 incidentally
re-labelled `mt6771` (by rewriting it with `ea_set`) but never touched `mt8788`.

### The chain, top to bottom

```
/vendor/etc/fstab.mt8788 unlabeled
  -> avc: denied { read } ... scontext=u:r:hal_bootctl_default:s0 tcontext=u:object_r:unlabeled:s0
  -> android.hardware.boot@1.2-service: "[libfs_mgr]ReadFstabFromFile(): cannot open file"
  -> "Could not initialize BootControl module"  -> HAL never registers with hwservicemanager
  -> vold::cp_needsCheckpoint() blocks forever in getServiceInternal<IBootControl>()
  -> vold holds its lock; every other vold binder thread piles up in MutexLockWithTimeout
  -> StorageManagerService.connectVold() -> IVold.setListener() never returns
  -> system_server parked in StartStorageManagerService
  -> sys.boot_completed never set -> boot animation loops forever
```

### The fix

```bash
adb root
adb shell mount -o rw,remount /vendor
adb shell chcon u:object_r:vendor_configs_file:s0 /vendor/etc/fstab.mt8788
```

Applied live: the HAL respawned, registered, vold unblocked, system_server finished, launcher came
up within seconds — no reflash, no reboot. Baked into `work/vendor_a_nofbe.img` and every derived
image via `ea_set -f work/vlabel.bin`.

**Audit result:** after the fix, `ls -RZ /vendor | grep unlabeled` returns nothing. The damage was
confined to those two files.

---

## 2. Display orientation — the UI was flipped, not touch

**Fix: one line in `/vendor/build.prop`.**

```
ro.surface_flinger.primary_display_orientation=ORIENTATION_180   ->   ORIENTATION_0
```

The panel is not physically inverted; the vendor's 180° rotation was rotating a correct image.
Touch was always right. Flashing `ORIENTATION_0` alone (image `work/vendor_or0.img`) boots normally
and produces an upright display with matching touch. **No rotation setting, no calibration matrix,
no backend change is required for this.**

### Confirmed non-routes for touch/rotation (do not retry)

| Route | Why it is dead |
|---|---|
| `ro.sf.hwrotation` | Absent from libsurfaceflinger.so, libSurfaceFlingerProp.so, surfaceflinger, libinputflinger.so, libinputreader.so. Not honoured. |
| IDC files | `libinputreader.so` exposes only `touch.{pressure,size,orientation,distance,coverage}.calibration`. **None invert position.** Stock vendor ships no IDC at all. |
| `tpd_calmat` / `tpd_calibrate_en` | MTK driver calibration matrix at `/sys/module/tpd_setting/parameters/`. Writable, but irrelevant — touch was never wrong. |
| `wm user-rotation lock 2` | Does rotate the input viewport to `orientation=2`, but also rotates the display, and crashes SF under `skiagl` (see §3). |

---

## 3. SurfaceFlinger aborts on screen capture under `skiagl` — REAL, NOT COSMETIC

```
Abort message: 'Unable to generate SkSurface. isTextureValid:0 dataspace:142671872'
  SurfaceFlinger::captureScreenCommon -> LayerRenderArea::render
  -> SkiaGLRenderEngine::drawLayers -> AutoBackendTexture::getOrCreateSurface
```

Any screen capture kills SurfaceFlinger, which restarts the whole framework (boot animation
reappears). This affects:

- **The Home button** — WindowManager takes a task snapshot for the recents thumbnail. Pressing
  Home in any app killed SF every time.
- **`screencap`** — silently returned 0 bytes.
- **Any display rotation** — the rotation animation captures the screen first.

### The fix

```
debug.renderengine.backend=gles      (default on this build is skiagl)
```

Verified: with `gles`, `screencap` returns real PNGs (~66 KB) and **SurfaceFlinger survived 5 h 21 m
of normal use with zero crashes**, where previously it died on every Home press.

`debug.*` props do **not** survive reboot. Persisting it requires a build.prop edit —
`work/vendor_gles.img` is built and verified for exactly that (one line different from
`work/vendor_or0.img`).

---

## 4. Recents button does nothing — the GSI is the Go edition

**Not a fault.** The Overview implementation is absent:

```
cmd package resolve-activity com.android.launcher3/com.android.quickstep.RecentsActivity
  -> No activity found
cmd package query-services -a android.intent.action.QUICKSTEP_SERVICE
  -> No services found
```

SystemUI is configured to call it
(`OverviewProxyService: mRecentsComponentName=com.android.launcher3/com.android.quickstep.RecentsActivity`)
but the installed launcher is `/system/system_ext/priv-app/Launcher3Go/Launcher3Go.apk`, which ships
without QuickStep. Pressing the square starts no activity and produces no crash. The only log line
is a benign `TaskPersister` complaint about the missing `/data/system_ce/0/recent_images` cleanup
directory.

**Reason:** the flashed GSI is `treble_arm64_boS` — model string `Phh-Treble Go`. The `o` is phh's
**Go edition**, for devices with <=2 GB RAM. This tablet has **6 GB** (`MemTotal: 6039100 kB`). The
wrong variant was chosen during the original pre-brick attempt and we inherited it.

### Options

| Option | Notes |
|---|---|
| Leave it | Everything else works; no app switcher. |
| `firmware/gsi_td_arm64ab.img` | TrebleDroid `treble_arm64_bvS`, **Android 15 / SDK 35**, vanilla (has QuickStep). 2147311616 B — fits `system_a` (2427691008 B). A15 on an A12 vendor is a 3-version Treble gap. Tried in an early session and failed, but that was under the unlabeled-fstab regime, so the result is void. |
| `firmware/gsi_aosp_userdebug.img` | Generic AOSP **Android 17 / SDK 37**. Five-version gap — very unlikely. |
| Download phh `bvS`/`bgS` for **Android 12** | **Best technical match** — same version as vendor, just non-Go. Not present locally. |

Swapping the GSI is low-risk now: `vendor` is independent and correct, and the boot patches in the
current system image were all compensating for the unlabeled fstab. Keep `work/gsi_nouv.img` as the
fallback.

---

## 5. What the flashed images actually contain

### vendor (`work/vendor_or0.img`, currently flashed)

| Change | Still needed? |
|---|---|
| `fstab.mt8788` + `fstab.mt6771` SELinux labels restored | **YES — this is the fix.** |
| `primary_display_orientation=ORIENTATION_0` | **YES — upright display.** |
| `check`, `resize`, `reservedsize=128m`, `checkpoint=block` stripped from the userdata fstab line | **Probably not.** `checkpoint=block` calls the `IBootControl` that was dead. |
| `wait_for_prop hwservicemanager.ready` commented out of `init.mt6771.rc`/`init.mt8788.rc` | **No.** `hwservicemanager.ready = true` on a healthy boot. |
| `exec_start wait_for_keymaster` commented out | **No.** keymaster runs. |
| `odsign.key.done` / `.verification.done` / `.verification.success` pre-set from `zzz-marker.rc` | **Probably not.** odsign needs keystore, which works. |
| `zzz-marker.rc` stage/property markers, `MARK_5*` probes in `init.mt6771.rc` | Diagnostic only; harmless. |

### system_a (`work/gsi_nouv.img`, currently flashed)

| Change | Still needed? |
|---|---|
| GSI sepolicy patch (session 9) | **Probably not** — and it violates a neverallow (see log/session-10.md 23b). |
| `exec_start update_verifier_nonencrypted` commented out of all three `on zygote-start` blocks | **Probably not.** update_verifier calls `IBootControl`, which now works. |
| 15 `MARK_Z*` probes in `on zygote-start` | Diagnostic only; harmless. |

**Do not revert these casually.** The device works. Revert one at a time, reboot after each.

---

## 6. Open questions

1. **Wifi WORKS** — verified session 13. Supplicant and wifi HAL running, real routing confirmed (`ping 8.8.8.8` 0%% loss). Baseline for any future GSI swap.
2. **Would a stock, unpatched GSI now boot?** Every boot patch was compensating for the label bug.
   Testable and would simplify the stack enormously.
3. **Was the TEE ever actually broken?** Session 6 concluded RPMB/keymaster failure. On a healthy
   boot both `keystore2` and `vendor.keymaster-4-1-trustkernel` run. The old evidence was probably
   the HAL failure cascading, not a TEE fault.

---

## 7. GSI version ceiling — VNDK (verified locally, session 13)

**An Android 15+ GSI almost certainly cannot run on this vendor.**

`/vendor/build.prop` line 30 declares:

```
ro.vndk.version=31
```

That is the vendor telling the system image *"my HAL binaries were compiled against Android 12's
C++ libraries — provide the v31 snapshot."* The system image satisfies it by shipping
`/system/apex/com.android.vndk.current.apex`, which mounts at `/apex/com.android.vndk.v31` and
contains the frozen 2022-era libraries (`android.hardware.configstore@1.0.so`,
`android.hardware.common-V2-ndk_platform.so`, ...).

Google deprecated VNDK in Android 14 and **removed it in Android 15**. Verified by inspecting the
`/system/apex` listing of the images we hold:

| Image | Android | `com.android.vndk.*` present? |
|---|---|---|
| `work/gsi_nouv.img` (running) | 12 | **yes** — `com.android.vndk.current.apex` |
| `firmware/gsi_td_arm64ab.img` | 15 | **no** |
| `firmware/gsi_aosp_userdebug.img` | 17 | **no** |

Without it, vendor HAL processes cannot link: no graphics, wifi, audio or camera HAL.

### Practical ceiling for a GSI swap

| LineageOS | Android | Outlook |
|---|---|---|
| 20 | 13 | **Safest.** VNDK 31 snapshot still shipped; one version above vendor. |
| 21 | 14 | **Probably fine.** VNDK deprecated but still present. |
| 22 / 23 | 15 / 16 | **Likely broken.** No VNDK for a VNDK-31 vendor. |

Not a certainty — a vendor whose HALs avoid VNDK entirely can survive without it — but an Android 12
MediaTek vendor does use it. **Cheap to test empirically:** `firmware/gsi_td_arm64ab.img` (A15) is
already on disk, `vendor` is unaffected by a `system_a` write, and `work/gsi_nouv.img` is the
rollback. One flash settles it.

### Related: how the vendor partition actually behaves

- fstab says `ro`; it mounts `ro`. It **can** be remounted rw only because the bootloader is
  unlocked and AVB verification is disabled, so `vendor_a` is plain **dm-linear**, not dm-verity.
- It is nevertheless **100% full**: ~1.8 MB slack, ~15 free inodes. Treat it as read-only and edit
  images offline. See the warning in [01-access.md](01-access.md).
- `vendor_a` is a *logical* partition inside `super`, mapped as `dm-1`. That is why raw writes go to
  `super` at offset `0x111400000`.
