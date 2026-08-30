# STATUS — Cwowdefu P12W

**Updated: 2026-08-30 (session 14).**

## DONE. The tablet runs LineageOS 20 (Android 13).

```
lineage_arm64_bvS/tdgsi_arm64_ab:13/TQ3A.230901.001/eng.crossg.20251022.010205:userdebug/test-keys
Android 13 · SDK 33 · security patch 2025-09-05
boot time ~110 s · 0 system_server crashes · recents works
```

A fastboot erase bricked this tablet in 2023, and no stock firmware for it exists.

## What is flashed

| Partition | Image | Offset |
|---|---|---|
| `system_a` | `downloads/lineage-20.0-20251021-UNOFFICIAL-arm64_bvS.img` — **unmodified** | `0x3c100000` len `0x85C80000` |
| `vendor` | `work/vendor_nodeepbuf.img` — SELinux label fix, `ORIENTATION_0`, `deep_buffer` removed | `0x111400000` len `0x25A15000` |
| `boot_a` | `work/bootmod/boot_goodkeys.img` (holds adb_keys) | `mtk w boot_a` |
| `vendor_boot_a` | `work/vendor_boot_noavb.img` | `mtk w vendor_boot_a` |

The removal of `deep_buffer` was an audio experiment, and it changed nothing. The image
`work/vendor_or0.img` is the same image with the stock audio policy.

To return to the known-good Android 12, run this command:

```bash
./scripts/mtk-write.sh 0x3c100000 0x90b3a000 work/gsi_nouv.img
```

## The three fixes that mattered

1. **`chcon u:object_r:vendor_configs_file:s0 /vendor/etc/fstab.mt8788`.** A `debugfs write` in
   session 6 deleted this label. The missing label stopped the boot_control HAL. That HAL hung
   vold, and vold parked system_server. **This cost twelve sessions.**
2. **`ro.surface_flinger.primary_display_orientation=ORIENTATION_0`.** The vendor rotated a display
   that was already correct. The first report said "touch is mirrored", but the picture was upside
   down.
3. **A non-Go GSI.** The first image was the Go edition from phh. It ships `Launcher3Go`, which has
   no QuickStep. That is why the recents button did nothing.

## Version ceiling: Android 13. Measured, not estimated.

| Android | Result |
|---|---|
| 12 | works |
| **13** | **works — current** |
| 14 | **impossible** — it needs a TEE-bound lockscreen key that this TEE refuses to issue |
| 15 and 16 | impossible — same requirement |

Android 14 added `migrateUserToSpWithBoundKeys`. It asks the TEE for a key bound to the Root of
Trust. This TEE refuses, because the bootloader is unlocked and AVB is disabled, so the Root of
Trust cannot be verified. On Android 14 keymaster then fails to register, keystore2 has no KeyMint,
and system_server crash-loops. Android 12 and Android 13 never make that request on a boot-critical
path, so keymaster registers and works. For the full chain and every workaround, read
[04-findings.md](04-findings.md) §4.

VNDK is **not** the ceiling. That earlier conclusion was wrong: Android 14 served 54 HALs with no
VNDK APEX at all. See [04-findings.md](04-findings.md) §5.

## Hardware status

**Works:** Wi-Fi · Bluetooth · USB OTG · microphone · video playback · camera capture ·
auto-rotate · brightness · touch · display · gestures · recents · battery reporting

**Does not work, and no fix exists without the vendor source code:**

- **Audio output.** It never worked, in any form. Every layer that software can reach is
  eliminated. See [04-findings.md](04-findings.md) §7. Bluetooth A2DP is not affected.
- **Vibration.** The motor and the kernel driver are present, but no vibrator HAL registers.
- **Gyroscope, compass, light and proximity.** The chips are present, but the kernel drivers do not
  exist.
- **Double-tap to wake and lift to wake.** No driver support. Use the power button.
- **Camera orientation and autofocus.** Both are inside the closed MediaTek camera HAL. As a
  workaround, use Open Camera from F-Droid, which has its own rotation setting.

**Untested:** GPS. The chip streams NMEA, but it has no A-GPS. It needs ~15 min outdoors under a
clear sky before a verdict is possible.

## If you continue this project

Nothing is blocked, and nothing is half-finished. These items are optional:

- Test GPS outdoors.
- Test Bluetooth audio to a car stereo. This is the intended satnav use case, and it is the only
  route to sound on this tablet.
- Delete the legacy vendor patches in [04-findings.md](04-findings.md) §10. Change one patch per
  flash, and reboot after each one. This is cosmetic, because the tablet already works.
