# 04 — What is actually true

**Current state, not history.** Anything in [log/](log/) that contradicts this file is out of date.
The chronological account of how each of these was found is in the session logs.

## Device state: WORKING

```
lineage_arm64_bvS/tdgsi_arm64_ab:13/TQ3A.230901.001/eng.crossg.20251022.010205:userdebug/test-keys
Android 13 · SDK 33 · security patch 2025-09-05
```

Boots unattended to the launcher in ~110 s, survives reboot, zero `system_server` crashes,
`sys.boot_completed=1`. `adb root` is available (it must first be enabled in Developer Options —
LineageOS gates it behind a toggle stored in `/data`).

---

## 1. THE ROOT CAUSE — one missing SELinux xattr

`/vendor/etc/fstab.mt8788` was labelled `u:object_r:unlabeled:s0`.

Session 6's FBE strip rewrote **both** vendor fstabs with `debugfs write`, which **silently drops
extended attributes**. Verified afterwards in the base image `work/vendor_a_nofbe.img`: *both*
`fstab.mt6771` and `fstab.mt8788` had no `security.selinux` xattr at all. Session 13 incidentally
re-labelled `mt6771` (by rewriting it with `ea_set`) but never touched `mt8788`.

`ro.hardware=mt8788` on this board, so `fstab.mt8788` is the one init actually reads. That is why
relabelling `mt6771` alone changed nothing.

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

Nothing in this chain logs an error at the point where it hangs. Every process involved is alive and
apparently healthy; each is simply waiting on the one below it.

### The fix

```bash
adb root
adb shell mount -o rw,remount /vendor
adb shell chcon u:object_r:vendor_configs_file:s0 /vendor/etc/fstab.mt8788
```

Applied live: the HAL respawned, registered, vold unblocked, system_server finished, launcher came
up within seconds — no reflash, no reboot. Baked into every derived vendor image via
`ea_set -f work/vlabel.bin`.

**Audit result:** after the fix, `ls -RZ /vendor | grep unlabeled` returns nothing. The damage was
confined to those two files.

---

## 2. Display orientation — the UI was flipped, not touch

**Fix: one line in `/vendor/build.prop`.**

```
ro.surface_flinger.primary_display_orientation=ORIENTATION_180   ->   ORIENTATION_0
```

The panel is not physically inverted; the vendor's 180° rotation was rotating an already-correct
image. Touch was always right. `ORIENTATION_0` alone produces an upright display with matching
touch. **No rotation setting, no calibration matrix, no input backend change is required.**

This was first reported as "touch is mirrored", and four flashes were spent attacking the touch
stack before the premise was checked. The confirmed dead ends are kept here so nobody repeats them:

| Route | Why it is dead |
|---|---|
| `ro.sf.hwrotation` | Absent from `libsurfaceflinger.so`, `libSurfaceFlingerProp.so`, `surfaceflinger`, `libinputflinger.so`, `libinputreader.so`. Not honoured. |
| IDC files | `libinputreader.so` exposes only `touch.{pressure,size,orientation,distance,coverage}.calibration`. **None invert position.** Stock vendor ships no IDC at all. |
| `tpd_calmat` / `tpd_calibrate_en` | MTK driver calibration matrix at `/sys/module/tpd_setting/parameters/`. Writable, but irrelevant — touch was never wrong. |
| `wm user-rotation lock 2` | Rotates the input viewport, but rotates the display with it. |

---

## 3. Recents button — a property of the GSI, now resolved

On the original phh `treble_arm64_boS` image the square button did nothing. The `o` is phh's **Go
edition**, for devices with <=2 GB RAM; it ships `/system/system_ext/priv-app/Launcher3Go`, which
has no QuickStep. SystemUI was calling an Overview activity that did not exist:

```
cmd package resolve-activity com.android.launcher3/com.android.quickstep.RecentsActivity
  -> No activity found
```

The wrong variant was chosen during the owner's original pre-brick attempt and inherited with the
device, which has **6 GB** of RAM. Any non-Go GSI fixes it. Confirmed on LineageOS 20:

```
resolve-activity  -> FOUND
QUICKSTEP_SERVICE -> 1 service
mIsEnabled=true, mBound=true
```

Recents, gestures and split-screen all work.

---

## 4. Version ceiling: Android 13. Established, not guessed.

| Android | Verdict |
|---|---|
| 12 | works (phh) |
| **13** | **works — current, and the ceiling** |
| 14 | **impossible** — mandatory TEE-bound lockscreen key |
| 15 / 16 | impossible — same requirement |

### The chain, measured end to end

```
bootloader unlocked  ->  verifiedbootstate=orange, and AVB disabled so LK measures nothing
  -> keymaster HAL sends an empty/unverifiable Root of Trust to the TEE
  -> TEE: "ERR KEYMASTER:root_of_trust_verify:277: Invalid Root of Trust. Device might be compromised"
  -> TEE: "ERR KEYMASTER:import_key:988: Not configured"
  -> keymaster@4.1 HAL runs (pid 800) but NEVER REGISTERS with hwservicemanager
  -> keystore2 has no KeyMint  ->  Error::Km(r#KEYMINT_NOT_CONFIGURED)
  -> LockSettingsService.migrateUserToSpWithBoundKeysLocked -> createSyntheticPasswordBlob fails
  -> FATAL EXCEPTION IN SYSTEM PROCESS -> zygote restarts it -> permanent crash loop
```

### Why 12 and 13 survive and 14 does not

`services.jar`, checked with `strings`:

| Image | `migrateUserToSpWithBoundKeys` |
|---|---|
| A12 phh | **0** |
| A13 LineageOS 20 | **0** |
| A14 LineageOS 21 | **1** |

Android 14 requires the lockscreen synthetic password to be **bound to a Keystore key**. A12 and A13
ask, tolerate refusal, and continue. This is one defect with two severities: on A12/A13 it only
breaks *setting* a lock screen (a well-known phh-treble complaint — phhusson issues #2104 and #2321,
both unresolved); on A14 it kills the boot.

Measured side by side:

| Check | A14 (LOS 21) | A13 (LOS 20) |
|---|---|---|
| `KEYMINT_NOT_CONFIGURED` | fatal, crash loop | **0 occurrences** |
| TEE "Invalid Root of Trust" | 8+ per boot | **0** |
| system_server fatals | continuous | **0** |

### Everything that was tried and did NOT work

| Attempt | Result |
|---|---|
| Fill the empty ROT properties | Added `androidboot.vbmeta.device_state`, `.digest`, `.avb_version`, `veritymode` to the boot cmdline. The properties took effect; **the TEE still rejected**. It validates digest *content*, not just presence — and no correct digest exists for modified unsigned images. |
| Spoof `verifiedbootstate=green` + `device_state=locked` | **Worse — the device boots straight to fastboot.** First-stage init sees a "verified/locked" claim that vbmeta contradicts, and refuses. Reverted. |
| Enrol a custom AVB key | LK has the machinery (`oem_avb_key`, `vbmeta_avb_key`, `avb_hal_verify_public_key`, "Cannot get custom public key"), but **`avb_custom_key` is unsupported (0 hits)** and the `oemkeystore` partition **does not exist in this device's GPT**. It would also require re-locking the bootloader, and the TEE's RPMB state is likely damaged from the original brick. |
| Patch `services.jar` to delete the requirement | Feasible — `services.jar` is **not dexpreopted**, so a patched dex would take effect. Rejected on cost: hours of dex surgery, and keystore stays dead underneath (no lock screen, no attestation, further crashes likely). |
| The `-vndklite` GSI variant | **Broken image** — ships no `com.android.runtime.apex`, so init cannot find linkerconfig. Bootloops before anything else. Use the main build. |

### Correction: the TEE failure is real, but it did not cause the A12 hang

Session 6 concluded "the TEE is broken". Session 13 declared that **disproven** because
`keystore2` and `vendor.keymaster-4-1-trustkernel` were both running on a healthy boot. Session 13
was wrong to retire it. Both statements are true at once:

- The A12 boot hang was the unlabeled fstab, **not** the TEE.
- The TEE **does** have a real, permanent Root-of-Trust failure. It is harmless on A12/A13 and fatal
  on A14.

A service being `running` is not the same as a service having **registered with hwservicemanager**.
The keymaster HAL does the former and never the latter.

---

## 5. VNDK is NOT the ceiling — this was wrong and is retained as a warning

An earlier session concluded that Android 15+ was impossible because `ro.vndk.version=31` in
`/vendor/build.prop` demands a VNDK v31 APEX that newer GSIs do not ship. The reasoning was clean,
the evidence (`ls /system/apex` across three images) was real, and **the conclusion was false.**

**Android 14 booted to a working framework with no VNDK APEX at all** — linkerconfig falls back
permissively, 54 HALs were served, and SurfaceFlinger, zygote, vold and adbd all came up. VNDK
absence degrades nothing measurable here. A14 died for the TEE reason in §4, which has nothing to do
with VNDK.

This was one of three confident wrong calls made in a row, each the first plausible story asserted
without opening a binary that was already on disk. **Check the artefact before naming a cause.**

---

## 6. SurfaceFlinger and the `skiagl` backend — phh A12 only

On the phh Android 12 GSI, any screen capture aborted SurfaceFlinger and restarted the framework:

```
Abort message: 'Unable to generate SkSurface. isTextureValid:0 dataspace:142671872'
  SurfaceFlinger::captureScreenCommon -> SkiaGLRenderEngine::drawLayers
```

That killed the Home button (WindowManager captures a task snapshot for the recents thumbnail),
`screencap` (returned 0 bytes), and every rotation animation. `debug.renderengine.backend=gles`
fixed it, and SurfaceFlinger then survived 5 h 21 m of use.

**This does not affect LineageOS 20.** Verified on the running device: `debug.renderengine.backend`
is unset (default `skiagl`), `screencap` returns a valid PNG, and the SurfaceFlinger pid is unchanged
across a capture with an uptime matching the boot. **Do not carry the `gles` workaround forward** —
it is a property of that phh build, not of this hardware.

---

## 7. Audio output — exhaustively eliminated, unfixable

**Audio output has never worked on this device, in any form.** No UI sounds, no media, speaker or
headphones. Occasional "chirps on touch" in headphones are **electrical crosstalk from the touch
panel**, not the audio subsystem — mistaking them for a working output path cost one flash.

### What is provably correct

- **Capture works.** The microphone records real speech through the full HAL, so the codec and I2S
  plumbing function in one direction.
- Framework: 13,060,096 frames written, volume 25/25, unmuted, correct signal power
  (-11.9 to -17.7 dB on the media thread).
- Policy/routing: all outputs correctly target `AUDIO_DEVICE_OUT_SPEAKER (0x2)`.
- Codec: `Speaker_Amp_Switch` and `Ext_Speaker_Amp_Switch` toggle On during playback and Off when
  idle — the HAL drives the analog path correctly.
- Kernel: `mtsndcard` present with all expected PCM devices.
- External amplifier: `speaker_amp` bound at i2c `6-0034`.

### What was tried and eliminated

| Attempt | Result |
|---|---|
| `persist.sys.phh.disable_fast_audio=1` | no change |
| `audio.deep_buffer.media=false` | no change |
| **Removing the `deep_buffer` mixPort from `/vendor/etc/audio_policy_configuration.xml`** | Media **did** move to the primary output (`AudioOut_D`, 2.8M frames) — **still silent.** This definitively killed the output-path theory. |
| `tinyplay` direct to PCM 0 with the amplifiers forced on | Silent. Inconclusive on its own, since manual `tinymix` cannot reproduce the HAL's full mixer setup — but the HAL's own setup is already known correct. |
| SELinux permissive test | Impossible — `setenforce` refuses ("Invalid argument"); the stock boot ramdisk is `ro.build.type=user`. |

### Conclusion

Every reachable layer — framework, audio policy, HAL, kernel mixer, PCM device, direct hardware
write — has been eliminated. The failure is in the analog output stage or the external amplifier:
either damaged by the original 2023 fastboot erase, or requiring a vendor initialisation sequence
that cannot be reproduced without MediaTek source for this board.

Bluetooth A2DP is unaffected — it is encoded in software and never touches the analog path.

---

## 8. Hardware inventory (LineageOS 20)

### Works

| | Evidence |
|---|---|
| Wi-Fi | connects, `ping 8.8.8.8` 0% loss |
| Bluetooth | pairs and works |
| Microphone | `org.lineageos.recorder` capture: 11 s, peak 0.433, RMS 0.066, crest 6.6x = real speech |
| USB OTG | confirmed with an adapter |
| HW video decode | 105 codec components, MTK codec2 libs, c2 HAL running |
| Accelerometer | registered and active (8 ms sampling); auto-rotate works |
| Camera capture | saves photos |
| Display, touch, rotation, recents, gestures, split-screen | all correct |
| Screen brightness | works |
| Battery reporting | level, voltage, temperature, health |

### Does not work — all kernel or HAL level, no source available

| | Root cause |
|---|---|
| **Audio output** | §7. Never worked, in any form. |
| Gyroscope, compass, light, proximity | Chips present (`1-000c msensor`, `1-0029 alsps`, `1-0069 gyro`) and the i2c devices are created, but **no driver binds** — `/sys/class/sensor/` holds only `m_acc_misc`. No sensor `.ko` modules exist in this kernel (only wifi, bt, gps, fm, fpsgo). The drivers are absent. |
| Vibration | Motor and kernel driver present (`/sys/devices/platform/regulator_vibrator/leds/vibrator`) but **no vibrator HAL is registered** — `lshal` shows none. Direct sysfs write is blocked by SELinux, and permissive is impossible. |
| Double-tap / lift to wake | No `/proc/touchpanel`, no gesture sysfs nodes, `mtk-tpd` is not a wake source, and no pickup/tilt/significant-motion sensor exists. Power button only. |
| Camera orientation | Both cameras report `Orientation: 0`. Not in any config file or DT property — it is inside the closed `android.hardware.camera.provider@2.6-impl-mediatek.so`. No RRO, no device_config, no phh property reaches it. **Workaround: Open Camera (F-Droid) has its own rotation setting.** |
| Camera autofocus (back camera soft) | `camera_main_af@72` actuator exists in the DT, but the HAL never drives it. HAL-internal. |
| SD card | No MMC devices and no slot detected. The chassis has no reader. |

### Untested

**GPS.** The chip is alive and streaming NMEA (`received 783 bytes`, AGC values, valid UTC), but it
reports 0 satellite status messages and the device carries **no SUPL/A-GPS configuration**, so only
slow cold starts are possible. It needs ~15 minutes outdoors under clear sky before being judged.

---

## 9. How the vendor partition behaves

- The fstab says `ro` and it mounts `ro`. It **can** be remounted rw only because the bootloader is
  unlocked and AVB verification is disabled, so `vendor_a` is plain **dm-linear**, not dm-verity.
- It is nevertheless **100% full**: ~1.8 MB slack, ~15 free inodes. Treat it as read-only and edit
  images offline. See the warning in [01-access.md](01-access.md).
- `vendor_a` is a *logical* partition inside `super`, mapped as `dm-1`. That is why raw writes go to
  `super` at offset `0x111400000`.

---

## 10. Legacy patches still present in the flashed images

Every one of these was compensating for the unlabeled fstab. They are **believed unnecessary** now,
but each is untested, so do not strip them casually. Revert **one at a time, rebooting after each.**

### vendor

| Change | Still needed? |
|---|---|
| `fstab.mt8788` + `fstab.mt6771` SELinux labels restored | **YES — this is the fix.** |
| `primary_display_orientation=ORIENTATION_0` | **YES — upright display.** |
| `check`, `resize`, `reservedsize=128m`, `checkpoint=block` stripped from the userdata fstab line | Probably not. `checkpoint=block` called the `IBootControl` that was dead. |
| `wait_for_prop hwservicemanager.ready` commented out of `init.mt6771.rc` / `init.mt8788.rc` | No. `hwservicemanager.ready = true` on a healthy boot. |
| `exec_start wait_for_keymaster` commented out | No. keymaster runs (it just never registers — §4). |
| `odsign.key.done` / `.verification.done` / `.verification.success` pre-set from `zzz-marker.rc` | Probably not. odsign needs keystore, which works. |
| `deep_buffer` mixPort removed from `audio_policy_configuration.xml` | **No — this achieved nothing.** Harmless, but `work/vendor_or0.img` restores stock behaviour. |
| `zzz-marker.rc` stage/property markers, `MARK_5*` probes | Diagnostic only; harmless. |

### system

The currently flashed `system_a` is the **unmodified** LineageOS 20 image. All of the system-side
patches below belong to the retired `work/gsi_nouv.img` (Android 12) and are listed only because
that image is the documented rollback target:

| Change | Note |
|---|---|
| GSI sepolicy patch | Violates a neverallow — see [log/session-10.md](log/session-10.md) §23b. |
| `exec_start update_verifier_nonencrypted` commented out of all three `on zygote-start` blocks | update_verifier called `IBootControl`, which is now healthy. |
| 15 `MARK_Z*` probes in `on zygote-start` | Diagnostic only. |

That a stock, unpatched GSI boots on this device **is now proven** — LineageOS 20 is flashed
verbatim, with no edits at all.

---

## 11. Wiping `/data` between GSI major versions is mandatory

The first LineageOS 20 boot crash-looped on:

```
SQLiteException: Can't downgrade database from version 20 to 19
  at org.lineageos.lineagesettings.LineageSettingsProvider.establishDbTracking
```

The Android 14 detour (LineageOS 21) had written its settings database at **version 20**; LOS 20
expects **19**, and SQLite refuses to downgrade. A `/data` wipe from recovery fixed it.

`adb root` could not be used to delete the database surgically: LineageOS gates root adb behind a
Developer Options toggle stored in `/data`, which is unreachable while the UI does not boot
(`"ADB Root access is disabled by system setting"`).

**Rule: wipe `/data` from recovery whenever changing GSI major version.** Different signing keys and
different settings-database schema versions both make stale `/data` fatal.
