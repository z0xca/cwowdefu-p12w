# STATUS — Cwowdefu P12W unbrick

**Updated: 2026-08-30 (session 13, cont.).**

## ⚠ DEVICE IS MID-FLASH — `system_a` IS PARTIALLY WRITTEN

A LineageOS 21 write died at **6.2%** (~143 MB of 2,285,854,720) on top of the working Android 12
GSI. **The tablet will not boot** until one of these single writes completes:

```bash
# Option A — finish the LineageOS 21 attempt
mtk wo 0x3c100000 0x883F6000 downloads/lineage-21.0-20250621-UNOFFICIAL-arm64_bvS-vndklite.img \
       --preloader firmware/preloader_gfh.bin

# Option B — restore the known-good Android 12 GSI (working tablet, ~4 min)
mtk wo 0x3c100000 0x90b3a000 work/gsi_nouv.img --preloader firmware/preloader_gfh.bin
```

**Nothing is damaged.** `vendor` (`work/vendor_or0.img`), `boot_a`, `vendor_boot_a` are untouched at
different offsets, and `backup_full/` covers every partition.

## Why the write died: BATTERY

```
this write:     6.2-6.9 MB/s  -> hard "Device disconnected" at ~23 s, then 0e8d:2001 (KPOC charging)
earlier today:  9.4-11.0 MB/s -> completed fine
backup read:    31.3 MB/s
```

Degraded throughput, then a hard disconnect, then the device entering charging mode on its own =
depletion after a dozen-plus power cycles and several GB of writes with no charging.
**Charge to a comfortable level before retrying.**

## ⚠ The udev rule was missing — and it caused hours of confusion

`/run/udev/rules.d/99-mtk.rules` had vanished (tmpfs, lost on a laptop restart). Symptom: the kernel
enumerates the tablet fine but mtkclient loops `Handshake failed, retrying` forever.

**Two misdiagnoses to avoid repeating:**
1. `lsusb` is **NOT INSTALLED** on this machine. It prints nothing and exits 0, which reads as "no
   device on the bus". **Use sysfs instead:**
   ```bash
   for d in /sys/bus/usb/devices/*/; do v=$(cat $d/idVendor 2>/dev/null); \
     [ "$v" = "0e8d" ] && echo "$v:$(cat $d/idProduct)"; done
   ```
   (`0e8d:e616` is the laptop's own Bluetooth — ignore it.)
2. Repeated handshake failures were blamed on "the preloader window closing too fast" and a BROM
   workaround was nearly attempted. **Check the udev rule at the FIRST handshake failure**, not the
   fifth. It is step 0 of [01-access.md](01-access.md) for exactly this reason.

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
2. **Wifi WORKS** (verified session 13): supplicant + wifi HAL running, `wlan0 172.21.0.208/24`, `ping 8.8.8.8` 0% loss, `restricted_networking_mode=null`. **This is the pre-swap baseline** — if Wi-Fi breaks after a GSI change, the GSI caused it.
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
