# 02 — Device reference

## Identity

| | |
|---|---|
| Model | Cwowdefu P12W (ASIN X003RJF9TJ), serial `P11WAMZ230800161` |
| SoC | MediaTek **MT8183** (`ro.soc.model`, `/proc/cpuinfo`), 8 cores, HW code 0x788 |
| Board | `tb8788p1_64_wifi_k419` |
| Name collision | `ro.board.platform=mt6771`, but **`ro.hardware=mt8788`** — read the note below |
| Storage | UFS 128 GB (127959826432 B) |
| RAM and ROM | 6 GB (`MemTotal: 6039100 kB`) and 128 GB |
| Build | `CWOWDEFU/P12W/P12W:12/SP1A.210812.016/20230818SMR2:user/release-keys` |
| Android | Android 12 vendor, kernel 4.19.191, `ro.vndk.version=31`, first_api_level 31 |
| Layout | A/B slots, Virtual A/B, no `misc`, no `init_boot` |
| Bootloader | UNLOCKED (Orange State warning) |
| ABI | arm64-v8a, armeabi-v7a, armeabi |

> **Three chip names refer to this one device, and the difference matters.** `MT8183` is the SoC
> name. `mt6771` is the MediaTek kernel platform family, and mtkclient prints both together as
> `MT6771/MT8385/MT8183/MT8666`. **`mt8788` is `ro.hardware`**, and init substitutes that value
> into `fstab.${ro.hardware}`. Therefore init reads `/vendor/etc/fstab.mt8788`, and
> `fstab.mt6771` is inert. A relabel of `mt6771` alone changes nothing, and that is why the root
> cause survived one extra session.

The original brick: the owner erased partitions in fastboot during a root attempt. They took no
backup. The PC that they used is wiped, so no shell history exists.

## USB mode IDs

| ID | Mode |
|---|---|
| `0e8d:0003` | BROM |
| `0e8d:2000` | Preloader |
| `0e8d:2001`, `0e8d:20ff` | **KPOC charging mode.** This is the vendor charger gadget. It is not evidence of Android userspace. |
| `0e8d:201c` | **AMBIGUOUS.** Read the note below. |
| `18d1:4ee0` | fastbootd |
| `18d1:d001` | Recovery. It offers an adb interface, but adbd crashes — see [05-eliminated.md](05-eliminated.md). |
| `0e8d:e616` | The internal Bluetooth of the host machine. Ignore it in USB scans. |

> **`0e8d:201c` does not identify a mode.** LK fastboot uses it, with the product string `Android`
> and `is-userspace: no`. A fully booted Android with adb enabled also uses it, because the GSI
> inherits the MediaTek vendor ID. The product string then becomes the name of the GSI, which is
> `TrebleDroid vanilla` on the current image.
>
> To read `201c` as "the device fell back to fastboot" is wrong, and that error cost time.
> Disambiguate by product string, or run these two commands:
>
> ```bash
> adb devices        # a serial listed as `device`  -> booted Android
> fastboot devices   # a serial listed              -> LK fastboot
> ```

## Raw offsets

These values are the arguments for `mtk ro` and `mtk wo`. The full GPT text is in
`logs/printgpt_preloader.log`.

| Region | Offset | Length | Command |
|---|---|---|---|
| `para` (BCB) | `0x108000` | `0x80000` | `mtk ro 0x108000 0x80000 work/para_X.bin` |
| `md_udc` (**the real `/metadata`**) | `0x7688000` | `0x169a000` | `mtk ro 0x7688000 0x169a000 work/md_udc_X.bin` |
| `super` metadata | `0x3c000000` | `0x800000` | `mtk ro 0x3c000000 0x800000 work/super_meta.bin` |
| `system_a` (in super) | `0x3c100000` | `0x90b3a000` | `mtk wo 0x3c100000 0x90b3a000 <gsi.img>` |
| `vendor_a` (in super) | `0x111400000` | `0x25A15000` | `mtk wo 0x111400000 0x25A15000 <vendor.img>` |
| `vbmeta_a` | `0x11500000` | 8 M (`0x800000`) | |
| `vbmeta_system_a` | `0x11d00000` | 8 M (`0x800000`) | |
| `vbmeta_vendor_a` | `0x12500000` | 11 M (`0xb00000`) | |
| `boot_a` | `0x1dd00000` | 64 M (`0x4000000`) | |
| `boot_b` | `0x33200000` | 64 M (`0x4000000`) | |
| `vendor_boot_a` | `0x21d00000` | 64 M (`0x4000000`) | |
| `super` | `0x3c000000` | 6 G (`0x180000000` = 6442450944 B) | |
| `userdata` | `0x1bc000000` | ~112 G | |
| `expdb` | partition at `0x188000` | 20 M (`0x1400000`) — the live ring is ~3 MB and starts at byte `17842178` | |

> **`/metadata` is the partition `md_udc`.** The partition with the literal name `metadata` appears
> in no fstab. An early session erased the wrong one.

> **CAUTION: `0x33200000` is `boot_b`, not `boot_a`.** An earlier version of this table gave
> `0x33200000` for `boot_a`. A write at that offset silently modifies the B slot. Every offset in
> the table above now matches `logs/printgpt_preloader.log`.

## super layout (live, verified in session 11)

Metadata v10.2, `virtual_ab_device`, 3 metadata slots.

| Logical | Sectors | Offset | Note |
|---|---|---|---|
| `system_a` | 4741584 | @2048 | = 2427691008 B = `0x90B3A000`, which is exactly the size of the GSI image. Someone resized it to match. |
| `vendor_a` | 1233064 | @6987776 | stock, intact, ~602 MB |
| `system_b` | 190920 | @6795264 | stock `system_other` (the odex slot), valid ext4 |
| `product_b`, `vendor_b` | empty extents | | normal here. **No `product_a` exists at all.** |

The directory `/ota/snapshots` in `/metadata` is empty, so no stale Virtual A/B snapshot state
exists.

## Image lineage

Every vendor image is **631328768 B**, and each one flashes to `0x111400000`. The chain below is
the working line. The earlier debugging branches (`vendor_earlyadb*`, `vendor_marker*`,
`vendor_nokmwait`, `vendor_nowait`) attacked the wrong problem, and later work superseded them.

```
vendor_a_nofbe.img              clean base, FBE stripped, SELinux labels restored
  └─ vendor_or0.img             + ORIENTATION_0            ← the real fix, stock audio policy
       └─ vendor_nodeepbuf.img  + deep_buffer mixPort removed   ← CURRENTLY FLASHED
```

The image `vendor_nodeepbuf.img` differs from `vendor_or0.img` in one file only, which is
`audio_policy_configuration.xml`. That change was an audio experiment, and it achieved nothing.
Either image works.

> **CAUTION: `firmware/gsi_a12_arm64ab.img` is not a pristine image.** An earlier session edited it
> in place. To get an unmodified copy, decompress `firmware/gsi_a12_arm64ab.img.xz`.

Other key artifacts:

| Path | What it is |
|---|---|
| `firmware/preloader_gfh.bin` | **THE KEY.** The preloader of the device itself, 284724 B. Every mtk command needs it. |
| `downloads/lineage-20.0-20251021-UNOFFICIAL-arm64_bvS.img` | **The currently flashed `system_a`**, unmodified |
| `work/gsi_nouv.img` | The phh Android 12 GSI, and the rollback target. Its fingerprint is `Phh/treble_arm64_boS/phhgsi_arm64_ab:12/SQ1A.220205.002/220208:userdebug/test-keys`. |
| `work/bootmod/boot_goodkeys.img` | The currently flashed `boot_a`. It carries adb_keys. |
| `work/vendor_boot_noavb.img` | The currently flashed `vendor_boot_a` |
| `work/vlabel.bin` | The SELinux label blob, 34 B **including the trailing NUL** |
| `work/zzz-marker3.rc` | The marker instrumentation, 1342 B — see [03-observability.md](03-observability.md) |
| `firmware/vendor_a.img` | The extracted stock vendor ext4, readable with debugfs |
| `firmware/system_b.img` | The extracted stock system_other ext4 |
| `backup_full/flash_0_to_userdata.bin` | **The trustworthy full backup**, 7449083904 B — see [06-gsi-install-runbook.md](06-gsi-install-runbook.md) §11 |
| `backup/super.bin` | 6442450944 B exactly. Trustworthy. Its metadata slot 2 holds the pre-brick partition table. |
| `backup/gpt.bin` | 90112 B exactly. Trustworthy. |
| `firmware/gsi_a12_arm64ab.img` | **This file IS the patched GSI.** An earlier session edited it in place. |
| `firmware/gsi_a12_arm64ab.img.xz` | The only pristine copy of that image. `xz -t` passes. |

Every path above is in [BINARY-MANIFEST.md](../BINARY-MANIFEST.md) with its size and mtime. None of
them are in git, because they total about 58 GB.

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

The label value is `u:object_r:vendor_configs_file:s0` plus a trailing NUL byte. Always copy it from
an existing vendor rc file with `ea_set -f`. Never type it. The size must stay exactly 631328768 B.

> **CAUTION: Never write `nvram`, `nvdata`, `nvcfg`, `proinfo`, `protect*`, `seccfg` or `otp`.**
> These partitions hold the IMEI and the per-unit security data. Nothing can regenerate them.

## Brick forensics — reconstructed from super metadata slot 2

The `super` partition keeps three metadata slots. The file `backup/super.bin` was read before any
work in this project, and its slot 2 still holds the pre-brick partition table. Slots 0 and 1 hold
the post-brick state.

**Stock layout (slot 2):**

| Logical | Sectors | Offset | Group | Attributes |
|---|---|---|---|---|
| `product_a` | 4187872 | @2048 | `main_a` | readonly |
| `system_a` | 2604520 | @4190208 | `main_a` | readonly |
| `system_b` | 190920 | @6795264 | `main_b` | readonly |
| `vendor_a` | 1233064 | @6987776 | `main_a` | readonly |

**Post-brick layout (slots 0 and 1):**

| Logical | Sectors | Offset | Group | Attributes |
|---|---|---|---|---|
| `product_a` | **gone entirely** | | | |
| `system_a` | 6564384 | **@2048** | **`default`** | **none** |
| `system_b`, `vendor_a` | unchanged | | | |

### What this proves

1. **Someone deleted `product_a`.** It held about 2.14 GB of stock Android that exists nowhere
   else.
2. **Someone deleted `system_a` and created it again.** They did not resize it. It moved to offset
   2048, which is exactly where `product_a` began, and it took that territory.
3. **They used `fastboot create-logical-partition`.** Stock partitions live in group `main_a` with
   the `readonly` attribute. The new partition is in group `default` with no attributes. That
   signature identifies manual creation, not a `fastboot flash` resize.
4. **The contents of `product_a` are physically overwritten**, because the GSI was written from
   sector 2048. They are unrecoverable.
5. **Nobody touched `vendor_a`.** It has the same offset, size, group and attributes as stock, so
   the hardware half is pristine.

### Reconstructed command sequence

The physical evidence supports this sequence with high confidence:

```
fastboot flashing unlock
fastboot reboot fastboot
fastboot delete-logical-partition product_a
fastboot delete-logical-partition system_a
fastboot create-logical-partition system_a 3360964608
fastboot flash system <gsi>.img
```

The device then bootlooped. The next step was fatal, and no GSI guide contains it:

```
fastboot erase vendor_boot_a
fastboot erase vendor_boot_b
```

The partition `vendor_boot` holds the first-stage ramdisk. Without it, nothing can mount. Sessions 3
and 4 rebuilt it, and that is why the device boots at all.

### Not attributable

- **The vbmeta flags.** `vbmeta_a` has Flags:3, which means hashtree and verification are disabled.
  The `BoardConfig.mk` from pola125 for this board carries
  `BOARD_AVB_MAKE_VBMETA_IMAGE_ARGS += --flags 3`, so **flags 3 can be stock**. The evidence fits
  either the OEM or a `--disable-verity` flash.
- **The blank `*_b` firmware partitions.** Many MediaTek A/B devices ship with only the A slot
  populated. This is probably factory state, not damage.
- **The TEE Root of Trust failure.** Nothing links it to a specific command. It can predate
  everything. See [04-findings.md](04-findings.md) §4.

### Ruled out

**Nobody flashed a Magisk boot patch.** Session 13 unpacked `backup/boot_a_full.bin` and found no
`.backup` directory, no `overlay.d` directory, and 0 string hits for Magisk.
