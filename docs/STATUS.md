# STATUS — Cwowdefu P12W

**Updated: 2026-08-30 (session 14).**

## *** DONE. The tablet runs LineageOS 20 / Android 13. ***

```
LineageOS 20.0-20251021-UNOFFICIAL-arm64_bvS
Android 13 / SDK 33 / security patch 2025-09-05
boots in ~110 s · 0 system_server crashes · recents working
```

From a tablet bricked by a fastboot erase in 2023, with no stock firmware in existence.

## What is flashed

| Partition | Image | Offset |
|---|---|---|
| `system_a` | `downloads/lineage-20.0-20251021-UNOFFICIAL-arm64_bvS.img` | `0x3c100000` len `0x85C80000` |
| `vendor` | `work/vendor_or0.img` — SELinux label fix + `ORIENTATION_0` | `0x111400000` len `0x25A15000` |
| `boot_a` | `work/bootmod/boot_goodkeys.img` (adb_keys) | `mtk w boot_a` |
| `vendor_boot_a` | `work/vendor_boot_noavb.img` | `mtk w vendor_boot_a` |

Rollback to the known-good Android 12: `mtk wo 0x3c100000 0x90b3a000 work/gsi_nouv.img`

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
| 15 / 16 | impossible — same, plus the `gles` RenderEngine is deleted |

Android 14 added `migrateUserToSpWithBoundKeys`. Your TEE rejects the Root of Trust because the
bootloader is unlocked and AVB is disabled, so keymaster never registers and keystore2 has no
KeyMint. A12/A13 ask, tolerate refusal, and continue. A14 dies. Full chain and every attempted
workaround: [04-findings.md](04-findings.md) §8.

## Open / untested

1. **Bluetooth** — expect trouble. The closest datapoint (Teclast T40S, same MT8183, same 4.19
   kernel) booted a GSI "minus Bluetooth". Workaround if needed: phh Treble Settings → Bluetooth →
   Mediatek, and disable A2DP offload.
2. **Home button / SurfaceFlinger** — under Android 12 the default `skiagl` backend aborted SF on
   every screen capture. **Test whether A13 still does this** before applying anything;
   `debug.renderengine.backend=gles` is the fix if it does.
3. **Camera, audio, video decode, sensors** — untested on A13.
4. **Wi-Fi** — worked on A12 (`ping` 0% loss). Re-test; that is the baseline.

## The rules this project paid for

1. **`debugfs write` destroys SELinux labels.** Restore with `ea_set -f`, verify with `ea_list`.
2. **Never edit `/vendor` in place** — it is 100% full; `sed -i` destroyed `build.prop`.
3. **One change per flash.** Two at once hung a boot and cost four flashes to untangle.
4. **Establish which side of a mismatch is wrong before theorising.**
5. **Check the udev rule at the FIRST handshake failure** — it dies on every laptop restart, and
   `lsusb` is not installed here (it prints nothing and exits 0; use sysfs).
6. **Wipe `/data` from recovery when changing GSI major version** — signing keys and settings-DB
   schema versions both make stale `/data` fatal.
