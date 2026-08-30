# STATUS — Cwowdefu P12W

**Updated: 2026-08-30 (session 14).**

## *** DONE. The tablet runs LineageOS 20 / Android 13. ***

```
lineage_arm64_bvS/tdgsi_arm64_ab:13/TQ3A.230901.001/eng.crossg.20251022.010205:userdebug/test-keys
Android 13 · SDK 33 · security patch 2025-09-05
boots in ~110 s · 0 system_server crashes · recents working
```

From a tablet bricked by a fastboot erase in 2023, with no stock firmware in existence.

## What is flashed

| Partition | Image | Offset |
|---|---|---|
| `system_a` | `downloads/lineage-20.0-20251021-UNOFFICIAL-arm64_bvS.img` — **unmodified** | `0x3c100000` len `0x85C80000` |
| `vendor` | `work/vendor_nodeepbuf.img` — SELinux label fix + `ORIENTATION_0` + `deep_buffer` removed | `0x111400000` len `0x25A15000` |
| `boot_a` | `work/bootmod/boot_goodkeys.img` (adb_keys) | `mtk w boot_a` |
| `vendor_boot_a` | `work/vendor_boot_noavb.img` | `mtk w vendor_boot_a` |

The `deep_buffer` removal was an audio experiment that changed nothing. `work/vendor_or0.img` is the
identical image with stock audio policy, if you want it back.

Rollback to the known-good Android 12:

```bash
./scripts/mtk-write.sh 0x3c100000 0x90b3a000 work/gsi_nouv.img
```

## The three fixes that mattered

1. **`chcon u:object_r:vendor_configs_file:s0 /vendor/etc/fstab.mt8788`** — our own session-6
   `debugfs write` had dropped the xattr. That one missing label killed the boot_control HAL, which
   hung vold, which parked system_server. **Twelve sessions.**
2. **`ro.surface_flinger.primary_display_orientation=ORIENTATION_0`** — the display was rotated when
   it should not have been. Reported as "touch is mirrored"; it was the picture that was upside down.
3. **A non-Go GSI** — the original image was phh's **Go edition**, which ships `Launcher3Go` with no
   QuickStep. That is why the recents button did nothing.

## Version ceiling: Android 13. Established, not guessed.

| Android | Verdict |
|---|---|
| 12 | works |
| **13** | **works — current** |
| 14 | **impossible** — requires a TEE-bound lockscreen key this TEE will not issue |
| 15 / 16 | impossible — same requirement |

Android 14 added `migrateUserToSpWithBoundKeys`. This TEE rejects the Root of Trust because the
bootloader is unlocked and AVB is disabled, so keymaster never registers and keystore2 has no
KeyMint. A12 and A13 ask, tolerate refusal, and continue. A14 dies. Full chain and every attempted
workaround: [04-findings.md](04-findings.md) §4.

VNDK is **not** the ceiling — that earlier conclusion was wrong, and Android 14 ran 54 HALs without
a VNDK APEX. See [04-findings.md](04-findings.md) §5.

## Hardware status

**Works:** Wi-Fi · Bluetooth · USB OTG · microphone · video playback · camera capture · auto-rotate ·
brightness · touch/display/gestures/recents · battery reporting

**Does not, and cannot be fixed without vendor source:**

- **Audio output** — never worked in any form. Every reachable layer eliminated; see
  [04-findings.md](04-findings.md) §7. Bluetooth A2DP is unaffected.
- **Vibration** — motor and kernel driver present, but no vibrator HAL is registered.
- **Gyro / compass / light / proximity** — chips present, no kernel drivers exist.
- **Double-tap / lift to wake** — no driver support; power button only.
- **Camera orientation + autofocus** — baked into the closed MediaTek camera HAL.
  Workaround: Open Camera (F-Droid) has its own rotation setting.

**Untested:** GPS — the chip streams NMEA but has no A-GPS, so it needs ~15 min outdoors with clear
sky before being judged.

## If you pick this up again

Nothing is blocked and nothing is half-finished. The remaining open items are all optional:

- Test GPS outdoors.
- Test Bluetooth audio to a car stereo (the intended satnav use case, and the only route to sound).
- Strip the legacy vendor patches listed in [04-findings.md](04-findings.md) §10 — one per flash,
  reboot after each. Purely cosmetic; the device works as it is.
