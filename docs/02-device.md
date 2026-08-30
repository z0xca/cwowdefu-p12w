# 02 — Device reference

## Identity

| | |
|---|---|
| Model | Cwowdefu P12W (ASIN X003RJF9TJ), serial `P11WAMZ230800161` |
| SoC | MediaTek **MT8183** (`ro.soc.model`, `/proc/cpuinfo`), 8 cores, HW code 0x788 |
| Board | `tb8788p1_64_wifi_k419` |
| Name collision | `ro.board.platform=mt6771`, but **`ro.hardware=mt8788`** — see below |
| Storage | UFS 128 GB (127959826432 B) |
| RAM/ROM | 6 GB / 128 GB |
| Build | `CWOWDEFU/P12W/P12W:12/SP1A.210812.016/20230818SMR2:user/release-keys` |
| Android | 12 vendor, kernel 4.19.191, VNDK/first_api_level 31 |
| Layout | A/B slots, Virtual A/B, no `misc`, no `init_boot` |
| Bootloader | UNLOCKED (Orange State warning) |
| ABI | arm64-v8a, armeabi-v7a, armeabi |

> **Three different chip names refer to this one device, and the difference is load-bearing.**
> `MT8183` is the marketing/SoC name. `mt6771` is the MediaTek kernel platform family. **`mt8788` is
> `ro.hardware`, which is what init substitutes into `fstab.${ro.hardware}`** — so the file init
> actually reads is `/vendor/etc/fstab.mt8788`, and `fstab.mt6771` is inert. Relabelling only
> `mt6771` therefore changed nothing, which is why the root cause survived an extra session.

Original brick: the owner erased partitions in fastboot during a root attempt. No backup was taken,
and the PC used has been wiped, so no shell history exists.

## USB mode IDs

| ID | Mode |
|---|---|
| `0e8d:0003` | BROM |
| `0e8d:2000` | Preloader |
| `0e8d:2001`, `0e8d:20ff` | **KPOC charging mode** (vendor's charger gadget — *not* evidence of Android userspace) |
| `0e8d:201c` | **AMBIGUOUS — see below.** LK fastboot *and* booted Android adb both use it. |
| `18d1:4ee0` | fastbootd |
| `18d1:d001` | Recovery (adb interface, but adbd crashes — see [05-eliminated.md](05-eliminated.md)) |
| `0e8d:e616` | Laptop's internal Bluetooth — ignore it in USB scans |

> **`0e8d:201c` does not identify a mode.** LK fastboot enumerates with it (product string
> `Android`, `is-userspace: no`), and so does a fully booted Android with adb enabled — the GSI
> inherits MediaTek's vendor ID, and the product string becomes the GSI's own (`TrebleDroid
> vanilla` on the current image). Reading `201c` as "the device fell back to fastboot" is wrong
> and has cost time.
>
> Disambiguate by product string, or definitively:
>
> ```bash
> adb devices        # a serial listed as `device`  -> booted Android
> fastboot devices   # a serial listed             -> LK fastboot
> ```

## Raw offsets used constantly

These are the `mtk ro` / `mtk wo` arguments. Full GPT text in `logs/printgpt_preloader.log`.

| Region | Offset | Length | Command |
|---|---|---|---|
| `para` (BCB) | `0x108000` | `0x80000` | `mtk ro 0x108000 0x80000 work/para_X.bin` |
| `md_udc` (**the real `/metadata`**) | `0x7688000` | `0x169a000` | `mtk ro 0x7688000 0x169a000 work/md_udc_X.bin` |
| `super` metadata | `0x3c000000` | `0x800000` | `mtk ro 0x3c000000 0x800000 work/super_meta.bin` |
| `system_a` (in super) | `0x3c100000` | `0x90b3a000` | `mtk wo 0x3c100000 0x90b3a000 <gsi.img>` |
| `vendor_a` (in super) | `0x111400000` | `0x25A15000` | `mtk wo 0x111400000 0x25A15000 <vendor.img>` |
| `vbmeta_a` | `0x11500000` | 8 M | |
| `vbmeta_system_a` | `0x11d00000` | | |
| `vbmeta_vendor_a` | `0x12500000` | | |
| `boot_a` | `0x33200000` | 64 M | |
| `super` | `0x3c000000` | 6 G (`0x18000000`) | |
| `userdata` | `0x1bc000000` | ~112 G | |
| `expdb` | ring starts at byte `17842178` | ~3 MB | |

> **`/metadata` is `md_udc`.** The partition literally named `metadata` appears in no fstab. An
> early session erased the wrong one.

## super layout (live, verified session 11)

Metadata v10.2, `virtual_ab_device`, 3 metadata slots.

| Logical | Sectors | Offset | Note |
|---|---|---|---|
| `system_a` | 4741584 | @2048 | = 2427691008 B = `0x90B3A000`, **exactly the GSI image size** — someone resized it to match |
| `vendor_a` | 1233064 | @6987776 | stock, intact, ~602 MB |
| `system_b` | 190920 | @6795264 | stock `system_other` (odex slot), valid ext4 |
| `product_b`, `vendor_b` | empty extents | | normal here; **no `product_a` exists at all** |

`/ota/snapshots` in `/metadata` is empty — no stale Virtual A/B snapshot state.

## Image lineage

All vendor images are **631328768 B** and flash to `0x111400000`. The chain below is the working
line; the earlier debugging branches (`vendor_earlyadb*`, `vendor_marker*`, `vendor_nokmwait`,
`vendor_nowait`) were all attempts at the wrong problem and are superseded.

```
vendor_a_nofbe.img              clean base, FBE stripped, SELinux labels restored
  └─ vendor_or0.img             + ORIENTATION_0            ← the real fix, stock audio policy
       └─ vendor_nodeepbuf.img  + deep_buffer mixPort removed   ← CURRENTLY FLASHED
```

`vendor_nodeepbuf.img` differs from `vendor_or0.img` only in `audio_policy_configuration.xml`. The
change was an audio experiment that achieved nothing; either image is fine.

Other key artifacts:

| Path | What |
|---|---|
| `firmware/preloader_gfh.bin` | **THE KEY** — the device's own preloader, 284724 B, required by every mtk call |
| `downloads/lineage-20.0-20251021-UNOFFICIAL-arm64_bvS.img` | **currently flashed `system_a`**, unmodified |
| `work/gsi_nouv.img` | phh Android 12 GSI — the rollback target |
| `work/bootmod/boot_goodkeys.img` | currently flashed `boot_a` (carries adb_keys) |
| `work/vendor_boot_noavb.img` | currently flashed `vendor_boot_a` |
| `work/vlabel.bin` | SELinux label blob, 34 B **with trailing NUL** |
| `work/zzz-marker3.rc` | marker instrumentation, 1342 B — see [03-observability.md](03-observability.md) |
| `firmware/vendor_a.img` | extracted stock vendor ext4, debugfs-readable |
| `firmware/system_b.img` | extracted stock system_other ext4 |
| `backup_full/flash_0_to_userdata.bin` | **the trustworthy full backup**, 7449083904 B — see [06-gsi-install-runbook.md](06-gsi-install-runbook.md) §11 |
| `backup/gpt.bin` | 90112 B exact — trustworthy |

Every path above is in [BINARY-MANIFEST.md](../BINARY-MANIFEST.md) with size and mtime. None of them
are in git — they total about 58 GB.

## Building a patched vendor image

```bash
cp work/vendor_a_nofbe.img work/vendor_new.img
debugfs -w -R "write work/zzz-marker3.rc /etc/init/zzz-marker.rc" work/vendor_new.img
debugfs -w -R "sif /etc/init/zzz-marker.rc mode 0100644" work/vendor_new.img
debugfs -w -R "sif /etc/init/zzz-marker.rc uid 0" work/vendor_new.img
debugfs -w -R "sif /etc/init/zzz-marker.rc gid 0" work/vendor_new.img
debugfs -w -R "ea_set -f work/vlabel.bin /etc/init/zzz-marker.rc security.selinux" work/vendor_new.img
e2fsck -fn work/vendor_new.img
```

Label value is `u:object_r:vendor_configs_file:s0` **plus a trailing NUL** — always copy it from an
existing vendor rc with `ea_set -f`, never type it. Size must stay exactly 631328768.

**Never touch:** `nvram`, `nvdata`, `nvcfg`, `proinfo`, `protect*`, `seccfg`, `otp` — IMEI and
security data.

## Brick forensics — reconstructed from super metadata slot 2

`super` keeps **three** metadata slots. `backup/super.bin` (read before any of our work) still holds
the **pre-brick partition table in slot 2**. Slots 0 and 1 are the post-brick state.

**Stock layout (slot 2):**

| Logical | Sectors | Offset | Group | Attrs |
|---|---|---|---|---|
| `product_a` | 4187872 | @2048 | `main_a` | readonly |
| `system_a` | 2604520 | @4190208 | `main_a` | readonly |
| `system_b` | 190920 | @6795264 | `main_b` | readonly |
| `vendor_a` | 1233064 | @6987776 | `main_a` | readonly |

**After (slots 0/1):**

| Logical | Sectors | Offset | Group | Attrs |
|---|---|---|---|---|
| `product_a` | **gone entirely** | | | |
| `system_a` | 6564384 | **@2048** | **`default`** | **none** |
| `system_b`, `vendor_a` | unchanged | | | |

### What this proves

1. **`product_a` was deleted.** It held ~2.14 GB of stock Android that exists nowhere else.
2. **`system_a` was deleted and re-created**, not resized. It moved to offset 2048 — exactly where
   `product_a` began — and swallowed its territory.
3. **It was created with `fastboot create-logical-partition`.** Stock partitions live in `main_a`
   with the `readonly` attribute; the new one is in the `default` group with no attributes. That
   group/attribute signature is the fingerprint of manual creation, not of a `fastboot flash` resize.
4. **`product_a`'s contents are physically overwritten** — the GSI was written from sector 2048.
   Unrecoverable.
5. **`vendor_a` was never touched** — same offset, same size, same group, same attributes as stock.
   The hardware half really is pristine.

### Reconstructed command sequence

High confidence (physical evidence):

```
fastboot flashing unlock
fastboot reboot fastboot
fastboot delete-logical-partition product_a
fastboot delete-logical-partition system_a
fastboot create-logical-partition system_a 3360964608
fastboot flash system <gsi>.img
```

Then, after it bootlooped — the fatal step, and *not* part of any GSI guide:

```
fastboot erase vendor_boot_a
fastboot erase vendor_boot_b
```

`vendor_boot` holds the first-stage ramdisk. Without it nothing can mount. We rebuilt it in
session 3-4, which is why the device boots as far as it now does.

### Not attributable

- **vbmeta flags.** `vbmeta_a` has Flags:3 (hashtree + verification disabled), but pola125's
  `BoardConfig.mk` for this board carries `BOARD_AVB_MAKE_VBMETA_IMAGE_ARGS += --flags 3` — so
  **flags 3 may be stock**. Consistent with either the OEM or a `--disable-verity` flash.
- **Blank `*_b` firmware partitions.** Many MTK A/B devices ship with only the A slot populated.
  Probably factory state, not damage.
- **The TEE/RPMB failure.** Nothing links it to a specific command. It may predate everything.
- **Whether a Magisk boot patch was flashed.** Checkable in ~2 min: unpack `backup/boot_a_full.bin`
  and look for Magisk's ramdisk signature. Not yet done.
