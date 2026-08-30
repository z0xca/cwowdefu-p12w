# 04 — What is true

**This file states the current position, not the history.** Anything in [log/](log/) that disagrees
with this file is out of date. The session logs hold the chronological account of each discovery.

## Device state: WORKING

```
lineage_arm64_bvS/tdgsi_arm64_ab:13/TQ3A.230901.001/eng.crossg.20251022.010205:userdebug/test-keys
Android 13 · SDK 33 · security patch 2025-09-05
```

The device boots unattended to the launcher in about 110 s. It survives a reboot, it produces zero
`system_server` crashes, and `sys.boot_completed` is 1. Root adb is available after you enable it in
Developer Options, because LineageOS gates it behind a toggle that lives in `/data`.

---

## 1. THE ROOT CAUSE — one missing SELinux xattr

The file `/vendor/etc/fstab.mt8788` had the label `u:object_r:unlabeled:s0`.

The FBE strip in session 6 rewrote both vendor fstab files with `debugfs write`, and that command
deletes extended attributes without a warning. A later inspection of the base image
`work/vendor_a_nofbe.img` confirmed it: neither `fstab.mt6771` nor `fstab.mt8788` had a
`security.selinux` xattr. Session 13 relabeled `mt6771` by accident, because it rewrote that file
with `ea_set`, but it never touched `mt8788`.

This board sets `ro.hardware=mt8788`, so `fstab.mt8788` is the file that init reads. That is why the
relabel of `mt6771` alone changed nothing.

### The chain, top to bottom

```
/vendor/etc/fstab.mt8788 unlabeled
  -> avc: denied { read } ... scontext=u:r:hal_bootctl_default:s0 tcontext=u:object_r:unlabeled:s0
  -> android.hardware.boot@1.2-service: "[libfs_mgr]ReadFstabFromFile(): cannot open file"
  -> "Could not initialize BootControl module"  -> the HAL never registers with hwservicemanager
  -> vold::cp_needsCheckpoint() blocks forever in getServiceInternal<IBootControl>()
  -> vold holds its lock, and every other vold binder thread piles up in MutexLockWithTimeout
  -> StorageManagerService.connectVold() -> IVold.setListener() never returns
  -> system_server parks in StartStorageManagerService
  -> sys.boot_completed stays unset -> the boot animation loops forever
```

No component in this chain logs an error at the point where it hangs. Every process stays alive and
looks healthy. Each one waits for the process below it.

### The fix

```bash
adb root
adb shell mount -o rw,remount /vendor
adb shell chcon u:object_r:vendor_configs_file:s0 /vendor/etc/fstab.mt8788
```

The result was immediate on the running device. The HAL respawned and registered, vold unblocked,
system_server finished, and the launcher appeared within seconds. No reflash and no reboot were
necessary. Every derived vendor image now carries the label through `ea_set -f work/vlabel.bin`.

**Audit result:** after the fix, `ls -RZ /vendor | grep unlabeled` returns nothing. The damage was
limited to those two files.

---

## 2. Display orientation — the UI was flipped, not the touch

The fix is one line in `/vendor/build.prop`:

```
ro.surface_flinger.primary_display_orientation=ORIENTATION_180   ->   ORIENTATION_0
```

The panel is not inverted physically. The vendor applied a 180° rotation to an image that was
already correct. Touch was always correct. `ORIENTATION_0` alone produces an upright display and
matching touch. **No rotation setting, no calibration matrix and no input backend change is
necessary.**

The first report described this as "touch is mirrored", and four flashes attacked the touch stack
before anybody verified that premise. These confirmed dead ends remain here so that nobody repeats
them:

| Route | Why it is dead |
|---|---|
| `ro.sf.hwrotation` | Absent from `libsurfaceflinger.so`, `libSurfaceFlingerProp.so`, `surfaceflinger`, `libinputflinger.so` and `libinputreader.so`. Nothing honors it. |
| IDC files | `libinputreader.so` exposes only `touch.{pressure,size,orientation,distance,coverage}.calibration`. **None of these invert position.** The stock vendor ships no IDC file at all. |
| `tpd_calmat` and `tpd_calibrate_en` | The MTK driver calibration matrix at `/sys/module/tpd_setting/parameters/`. It is writable, but irrelevant, because touch was never wrong. |
| `wm user-rotation lock 2` | It rotates the input viewport, but it rotates the display with it. |

---

## 3. Recents button — a property of the GSI, now resolved

On the original phh `treble_arm64_boS` image, the square button did nothing. The letter `o` marks
the Go edition from phh, which targets devices with 2 GB of RAM or less. That edition ships
`/system/system_ext/priv-app/Launcher3Go`, which has no QuickStep. SystemUI called an Overview
activity that did not exist:

```
cmd package resolve-activity com.android.launcher3/com.android.quickstep.RecentsActivity
  -> No activity found
```

The owner chose the wrong variant during the original pre-brick attempt, and this project inherited
it. This tablet has 6 GB of RAM (`MemTotal: 6039100 kB`). Any non-Go GSI corrects the fault.
LineageOS 20 confirms it:

```
resolve-activity  -> FOUND
QUICKSTEP_SERVICE -> 1 service
mIsEnabled=true, mBound=true
```

Recents, gestures and split-screen all work.

---

## 4. Version ceiling: Android 13. Measured, not estimated.

| Android | Result |
|---|---|
| 12 | works (phh) |
| **13** | **works — current, and the ceiling** |
| 14 | **impossible** — it needs a TEE-bound lockscreen key |
| 15 and 16 | impossible — same requirement |

### The chain on Android 14, measured end to end

Every line below was measured on LineageOS 21 (Android 14). Android 13 does not reach this chain.

```
bootloader unlocked  ->  verifiedbootstate=orange, and AVB disabled so LK measures nothing
  -> the keymaster HAL sends an empty, unverifiable Root of Trust to the TEE
  -> TEE: "ERR KEYMASTER:root_of_trust_verify:277: Invalid Root of Trust. Device might be compromised"
  -> TEE: "ERR KEYMASTER:import_key:988: Not configured"
  -> the keymaster@4.1 HAL runs (pid 800) but NEVER REGISTERS with hwservicemanager
  -> keystore2 has no KeyMint  ->  Error::Km(r#KEYMINT_NOT_CONFIGURED)
  -> LockSettingsService.migrateUserToSpWithBoundKeysLocked -> createSyntheticPasswordBlob fails
  -> FATAL EXCEPTION IN SYSTEM PROCESS -> zygote restarts it -> permanent crash loop
```

### Why 12 and 13 survive and 14 does not

The `strings` command on `services.jar` gives this result:

| Image | Hits for `migrateUserToSpWithBoundKeys` |
|---|---|
| A12 phh | **0** |
| A13 LineageOS 20 | **0** |
| A14 LineageOS 21 | **1** |

Android 14 binds the lockscreen synthetic password to a Keystore key. Android 12 and Android 13
request that key, accept the refusal, and continue.

This is one defect with two severities. On Android 12 and 13 it only stops a lock screen from being
set, which is a well-known phh-treble complaint. The phhusson issues #2104 and #2321 both describe
it, and both are unresolved. On Android 14 it stops the boot.

The measured comparison:

| Check | A14 (LOS 21) | A13 (LOS 20) |
|---|---|---|
| `KEYMINT_NOT_CONFIGURED` | fatal, crash loop | **0 occurrences** |
| TEE "Invalid Root of Trust" | 8 or more per boot | **0** |
| system_server fatal errors | continuous | **0** |

### Everything that was tried, and what it did

| Attempt | Result |
|---|---|
| Fill the empty ROT properties | The boot cmdline gained `androidboot.vbmeta.device_state`, `.digest`, `.avb_version` and `veritymode`. The properties took effect, and **the TEE still rejected the Root of Trust**. Therefore the TEE validates the content of the digest, not its presence, and no correct digest exists for a modified unsigned image. |
| Spoof `verifiedbootstate=green` and `device_state=locked` | **This is worse. The device boots straight to fastboot.** First-stage init reads a "verified and locked" claim that vbmeta contradicts, and it refuses to continue. This change was reverted. |
| Enroll a custom AVB key | LK holds the machinery: `oem_avb_key`, `vbmeta_avb_key`, `avb_hal_verify_public_key` and the string "Cannot get custom public key". However **`avb_custom_key` is unsupported (0 hits)**, and the `oemkeystore` partition **does not exist in the GPT of this device**. This route also needs a locked bootloader, and the RPMB state of the TEE is probably damaged from the original brick. |
| Patch `services.jar` to delete the requirement | This is feasible, because `services.jar` is **not dexpreopted**, so a patched dex takes effect. It was rejected on cost. It needs hours of dex surgery, and keystore stays dead underneath, which means no lock screen, no attestation, and probably more crashes. |
| The `-vndklite` GSI variant | **The image is broken.** It ships no `com.android.runtime.apex`, so init cannot find linkerconfig. It bootloops before anything else happens. Use the main build. |

### Correction: the TEE failure is conditional, and Android 13 never triggers it

Session 6 concluded that the TEE was broken. Session 13 called that conclusion disproven. An earlier
version of this file then reinstated it in the present tense, and claimed that the keymaster HAL
"never registers". **Measurement on the running Android 13 device contradicts that claim:**

```
lshal --neat --types=b   (as root)
  DM,FC Y android.hardware.keymaster@4.0::IKeymasterDevice/default   0/1  768
  DM,FC Y android.hardware.keymaster@4.1::IKeymasterDevice/default   0/1  768
dmesg | grep -c "Invalid Root of Trust"       -> 0
logcat -d -b all | grep -c KEYMINT_NOT_CONFIGURED -> 0
```

On Android 13 the keymaster HAL registers, it serves from pid 768, and the TEE logs no
Root-of-Trust error at all. The accurate statement is therefore:

- The Root of Trust **is** unverifiable on this device. `ro.keymaster.xxx.verifiedbootstate` is
  `orange` and `ro.keymaster.xxx.vbmeta_state` is `unlocked`, read from the running device.
- That failure is **conditional**. It appears only when a client asks the TEE to issue a key bound
  to the Root of Trust. Android 12 and Android 13 never make that request on a boot-critical path,
  so keymaster registers and works.
- Android 14 makes that request during lockscreen migration. The TEE refuses, keymaster then fails
  to register, keystore2 has no KeyMint, and system_server dies.
- The Android 12 boot hang was the unlabeled fstab, **not** the TEE.

---

## 5. VNDK is NOT the ceiling — this conclusion was wrong

An earlier session concluded that Android 15 and above were impossible. The reason given was
`ro.vndk.version=31` in `/vendor/build.prop`, which demands a VNDK v31 APEX that newer GSIs do not
ship.
The reasoning was clean, the evidence was real (`ls /system/apex` across three images), and **the
conclusion was false.**

**Android 14 booted to a working framework with no VNDK APEX at all.** linkerconfig falls back
permissively, 54 HALs were served, and SurfaceFlinger, zygote, vold and adbd all started. The
absence of VNDK degrades nothing that anybody measured here. Android 14 died for the TEE reason in
§4, which has no connection to VNDK.

This was one of three confident wrong calls in a row. Each one was the first plausible story,
asserted without opening a binary that was already on disk. **Read the artifact before you name a
cause.**

---

## 6. SurfaceFlinger and the `skiagl` backend — phh Android 12 only

On the phh Android 12 GSI, any screen capture aborted SurfaceFlinger and restarted the framework:

```
Abort message: 'Unable to generate SkSurface. isTextureValid:0 dataspace:142671872'
  SurfaceFlinger::captureScreenCommon -> SkiaGLRenderEngine::drawLayers
```

That fault killed the Home button, because WindowManager captures a task snapshot for the recents
thumbnail. It also killed `screencap`, which returned 0 bytes, and every rotation animation. The
property `debug.renderengine.backend=gles` corrected it, and SurfaceFlinger then survived 5 h 21 min
of use.

**This fault does not affect LineageOS 20.** Measured on the running device: `/vendor/build.prop`
sets `debug.renderengine.backend=skiagl`, and `getprop` returns `skiagl`. Under that same backend,
`screencap` returns a valid PNG. The SurfaceFlinger pid does not change across a capture, and the
elapsed time of that process matches the uptime of the device.

The flashed vendor image therefore selects the exact backend that killed SurfaceFlinger on the phh
Android 12 build, and LineageOS 20 handles it correctly. **Do not carry the `gles` workaround
forward.** The fault belonged to that phh build, not to this hardware.

---

## 7. Audio output — eliminated at every layer, and unfixable

**Audio output has never worked on this device, in any form.** There are no UI sounds and no media
sound, through the speaker or through headphones.

Occasional "chirps on touch" in headphones are electrical crosstalk from the touch panel, not the
audio subsystem. One flash was spent because somebody read them as a working output path.

### What is proven correct

- **Capture works.** The microphone records real speech through the full HAL, so the codec and the
  I2S plumbing function in one direction.
- Framework: 13,060,096 frames written, volume 25/25, unmuted, and correct signal power of -11.9 to
  -17.7 dB on the media thread.
- Policy and routing: every output correctly targets `AUDIO_DEVICE_OUT_SPEAKER (0x2)`.
- Codec: `Speaker_Amp_Switch` and `Ext_Speaker_Amp_Switch` go to On during playback, and to Off during
  idle. Therefore the HAL drives the analog path correctly.
- Kernel: `mtsndcard` is present with all expected PCM devices.
- External amplifier: `speaker_amp` is bound at i2c `6-0034`.

### What was tried, and what it did

| Attempt | Result |
|---|---|
| `persist.sys.phh.disable_fast_audio=1` | no change |
| `audio.deep_buffer.media=false` | no change |
| **Remove the `deep_buffer` mixPort from `/vendor/etc/audio_policy_configuration.xml`** | Media **did** move to the primary output (`AudioOut_D`, 2.8M frames), and it was **still silent**. This killed the output-path theory. |
| `tinyplay` direct to PCM 0, with both amplifiers forced on | Silent. This result is inconclusive on its own, because a manual `tinymix` cannot reproduce the full mixer setup of the HAL. However the setup that the HAL itself performs is already known to be correct. |
| An SELinux permissive test | Impossible. `setenforce` refuses with "Invalid argument", because the stock boot ramdisk sets `ro.build.type=user`. |

### Conclusion

Every layer that software can reach is eliminated: the framework, the audio policy, the HAL, the
kernel mixer, the PCM device, and a direct hardware write. The fault is in the analog output stage
or in the external amplifier. Either the original 2023 fastboot erase damaged it, or it needs a
vendor initialization sequence. Nobody can reproduce that sequence without MediaTek source code for
this board.

Bluetooth A2DP is not affected, because software encodes it and it never touches the analog path.

---

## 8. Hardware inventory (LineageOS 20)

### Works

| Feature | Evidence |
|---|---|
| Wi-Fi | connects, and `ping 8.8.8.8` reports 0% loss |
| Bluetooth | pairs and works |
| Microphone | an `org.lineageos.recorder` capture of 11 s: peak 0.433, RMS 0.066, crest factor 6.6x, which is real speech |
| USB OTG | confirmed with an adapter |
| Hardware video decode | 105 codec components, the MTK codec2 libraries, and a running c2 HAL |
| Accelerometer | registered and active at 8 ms sampling, so auto-rotate works |
| Camera capture | saves photos |
| Display, touch, rotation, recents, gestures, split-screen | all correct |
| Screen brightness | works |
| Battery reporting | level, voltage, temperature and health |

### Does not work

Every fault below is at the kernel level or the HAL level, and no source code is available.

| Feature | Root cause |
|---|---|
| **Audio output** | §7. It never worked, in any form. |
| Gyroscope, compass, light, proximity | The chips are present (`1-000c msensor`, `1-0029 alsps`, `1-0069 gyro`) and the i2c devices are created, but **no driver binds**. `/sys/class/sensor/` holds only `m_acc_misc`. This kernel has no sensor `.ko` modules, only wifi, bt, gps, fm and fpsgo. The drivers are absent. |
| Vibration | The motor and the kernel driver are present at `/sys/devices/platform/regulator_vibrator/leds/vibrator`, but **no vibrator HAL registers**, and `lshal` shows none. SELinux blocks a direct sysfs write, and permissive mode is impossible. |
| Double-tap to wake, lift to wake | There is no `/proc/touchpanel` and there are no gesture sysfs nodes. `mtk-tpd` is not a wake source, and no pickup, tilt or significant-motion sensor exists. Use the power button. |
| Camera orientation | Both cameras report `Orientation: 0`. This value is not in a configuration file and not in a DT property. It is inside the closed `android.hardware.camera.provider@2.6-impl-mediatek.so`. No RRO, no device_config and no phh property reaches it. **Workaround: Open Camera from F-Droid has its own rotation setting.** |
| Camera autofocus (the back camera is soft) | The actuator `camera_main_af@72` exists in the DT, but the HAL never drives it. This is internal to the HAL. |
| SD card | No card is present and none can be mounted. Two MMC host controllers exist (`/sys/class/mmc_host/mmc0`, `mmc1`), but neither enumerates a card, and `vdc volume list` returns nothing. The nodes `/dev/block/mmcblk0boot0` and `mmcblk0boot1` exist with no `mmcblk0` behind them. Main storage is UFS: `11270000.ufshci`, with `super` at `/dev/block/sdc49`. |

### Untested

**GPS.** The chip is alive and streams NMEA: `received 783 bytes`, AGC values, and a valid UTC time.
However it reports 0 satellite status messages, and the device carries no SUPL or A-GPS
configuration. Therefore only slow cold starts are possible. It needs about 15 min outdoors under a
clear sky before a verdict is possible.

---

## 9. How the vendor partition behaves

- The fstab says `ro`, and the partition mounts `ro`. A remount to rw is possible only because the
  bootloader is unlocked and AVB verification is disabled. Therefore `vendor_a` is plain dm-linear,
  not dm-verity.
- The partition is **100% full**, with about 1.8 MB of slack and about 15 free inodes. Treat it as
  read-only and edit images offline. See the warning in [01-access.md](01-access.md).
- `vendor_a` is a logical partition inside `super`, and it maps as `dm-1`. That is why raw writes go
  to `super` at offset `0x111400000`.

---

## 10. Legacy patches still present in the flashed images

Every patch below compensated for the unlabeled fstab. They are probably unnecessary now, but
nobody has tested that. Do not strip them all at once. Revert one patch per flash, and reboot after
each one.

### vendor

| Change | Still necessary? |
|---|---|
| The SELinux labels on `fstab.mt8788` and `fstab.mt6771` | **YES. This is the fix.** |
| `primary_display_orientation=ORIENTATION_0` | **YES. This gives an upright display.** |
| `check`, `resize`, `reservedsize=128m` and `checkpoint=block` stripped from the userdata fstab line | Probably not. `checkpoint=block` called the `IBootControl` that was dead. |
| `wait_for_prop hwservicemanager.ready` commented out of `init.mt6771.rc` and `init.mt8788.rc` | No. `hwservicemanager.ready` is true on a healthy boot. |
| `exec_start wait_for_keymaster` commented out | No. keymaster runs and registers on Android 13 — see §4. |
| `odsign.key.done`, `.verification.done` and `.verification.success` pre-set from `zzz-marker.rc` | Probably not. odsign needs keystore, and keystore works. |
| The `deep_buffer` mixPort removed from `audio_policy_configuration.xml` | **No. This achieved nothing.** It is harmless, and `work/vendor_or0.img` restores stock behavior. |
| The `zzz-marker.rc` stage and property markers, and the `MARK_5*` probes | Diagnostic only. Harmless. |

### system

The currently flashed `system_a` is the **unmodified** LineageOS 20 image. Every system-side patch
below belongs to the retired `work/gsi_nouv.img` (Android 12). They are listed only because that
image is the documented rollback target.

| Change | Note |
|---|---|
| The GSI sepolicy patch | It violates a neverallow rule. See [log/session-10.md](log/session-10.md) §23b. |
| `exec_start update_verifier_nonencrypted` commented out of all three `on zygote-start` blocks | update_verifier called `IBootControl`, which is healthy now. |
| The 15 `MARK_Z*` probes in `on zygote-start` | Diagnostic only. |

A stock, unpatched GSI now boots on this device, and that is proven. LineageOS 20 is flashed
verbatim, with no edits.

---

## 11. A `/data` wipe between GSI major versions is mandatory

The first LineageOS 20 boot crash-looped with this error:

```
SQLiteException: Can't downgrade database from version 20 to 19
  at org.lineageos.lineagesettings.LineageSettingsProvider.establishDbTracking
```

LineageOS 21, which was the Android 14 detour, wrote its settings database at version 20. LineageOS
20 expects version 19, and SQLite refuses to downgrade. A `/data` wipe from recovery corrected it.

Root adb cannot delete the database surgically. LineageOS gates root adb behind a Developer
Options toggle that lives in `/data`, and that setting is unreachable while the UI does not boot.
The error is `ADB Root access is disabled by system setting`.

> **CAUTION: Wipe `/data` from recovery whenever you change the GSI major version.** Different
> signing keys and different settings-database schema versions both make a stale `/data` fatal.
