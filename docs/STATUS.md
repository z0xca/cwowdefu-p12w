# STATUS — Cwowdefu P12W unbrick

**Updated: 2026-08-29 (session 13).**

## *** THE TABLET WORKS ***

Cold boot to launcher in 45-80 s, unattended, survives reboot. `adb root` shell. Display upright,
touch correct, Home button working, `keystore2` + TrustKernel keymaster running, hwcomposer at
~21 fps.

## The two fixes that did it

```
1. /vendor/etc/fstab.mt8788  ->  security.selinux = u:object_r:vendor_configs_file:s0
2. /vendor/build.prop        ->  ro.surface_flinger.primary_display_orientation=ORIENTATION_0
```

Fix 1 was the twelve-session bug — our own `debugfs write` in session 6 dropped the xattr, which
killed the boot_control HAL, which hung vold, which parked system_server. Fix 2 was the display
being rotated when it shouldn't be. Full chain in [04-findings.md](04-findings.md).

## Currently flashed

| Partition | Image |
|---|---|
| `vendor` | `work/vendor_or0.img` — label fix + `ORIENTATION_0` |
| `system_a` | `work/gsi_nouv.img` — phh A12 **Go** GSI, sepolicy patch, `update_verifier` removed |
| `boot_a` | `work/bootmod/boot_goodkeys.img` (adb_keys) |
| `vendor_boot_a` | `work/vendor_boot_noavb.img` |

`work/vendor_final.img` **does not boot** — failed two-change experiment, keep only as a warning.

## Next action — flash `work/vendor_gles.img`

Built and verified; **one line** differs from what is running:
`debug.renderengine.backend=skiagl -> gles`.

```bash
mtk wo 0x111400000 0x25A15000 work/vendor_gles.img
```

**Not cosmetic.** Under the default `skiagl`, every screen capture aborts SurfaceFlinger and
restarts the framework — which means **the Home button kills the UI in any app**, and `screencap`
returns 0 bytes. `gles` was verified over 5 h 21 m with zero crashes, but `debug.*` props do not
survive reboot, so it must be baked into build.prop.

## Open items

1. **Recents does nothing** — the GSI is phh's **Go edition** (`treble_arm64_boS`, model
   `Phh-Treble Go`) and `Launcher3Go` ships without QuickStep. Needs a different GSI; options in
   [04-findings.md](04-findings.md) §4. This tablet has 6 GB RAM; Go targets <=2 GB.
2. **Wifi WORKS** (verified session 13): supplicant + wifi HAL running, `wlan0 172.21.0.208/24`, `ping 8.8.8.8` 0%% loss, `restricted_networking_mode=null`. **This is the pre-swap baseline** — if Wi-Fi breaks after a GSI change, the GSI caused it.
3. **Would a stock, unpatched GSI now boot?** Every boot patch was compensating for the label bug.
   Worth testing; would simplify the stack a lot.

## The rules this project paid for

1. **`debugfs write` destroys SELinux labels.** Restore `security.selinux` with `ea_set -f` on every
   file written, value including the trailing NUL; verify with `ea_list` before flashing.
2. **Never edit `/vendor` in place on the device.** It is 100% full (~1.8 MB slack, 16 free inodes);
   a `sed -i` destroyed `build.prop` outright. Build offline, then flash.
3. **One change per flash.** Two changes in one image hung the boot and cost four flashes to
   untangle.
4. **Establish which side of a mismatch is wrong before theorising.** "Touch is mirrored" was
   actually "the display is upside down"; the wrong premise cost hours.
