# 05 — Settled: do not do these again

Every entry below cost real time, and each one carries the evidence that killed it. **Read this file
before you propose anything.**

## Hypotheses eliminated with evidence

| Hypothesis | Result and evidence |
|---|---|
| The super metadata is corrupt | **NO.** A live metadata read (`mtk ro 0x3c000000 0x800000`) gives a clean lpdump: v10.2, `virtual_ab_device`, and `system_a` = 4741584 sectors at 2048, which is exactly the GSI size. It is mappable and consistent. |
| The GSI image is bad | **NO.** `work/gsi_earlyadb.img` passes e2fsck, the sepolicy patch is present, the size is exact, and an on-device read-back of the first 16 MB matched the source byte for byte. |
| Stale Virtual A/B snapshots in `/metadata` | **NO.** A read of `md_udc` shows valid ext4, 36 files, and an **empty** `/ota/snapshots`. |
| `/metadata` is corrupt | **NO.** `e2fsck -fy` recovers the journal and reports 0 errors. |
| The `e2fsck` binary is missing | **NO.** It is present in both ramdisk locations, and fs_mgr mounts anyway. |
| The first-stage mount of `product` fails | It was removed. **No change.** |
| AVB on `system` blocks the boot | `avb=` and `avb_keys=` were stripped. **No change.** |
| A SurfaceFlinger or HWC deadlock | **REFUTED.** The death happens about 13 s earlier. |
| Second-stage init does not run | **REFUTED** by the session 12 markers. It completes four stages. |
| The stall happens before `on post-fs` | **REFUTED.** `MARK_4_postfs` fires, and the BCB reason proved that `post-fs-data` was reached once. |

## Approaches that cannot work on this hardware

- **Any bootconfig-based image.** bootconfig needs kernel 5.6 or later, and this device runs
  4.19.191. It is completely inert.
- **SELinux permissive, in any form.** The boot ramdisk sets `ro.build.type=user`, so permissive can
  never be enabled here. `androidboot.selinux=permissive` in the cmdline does not produce
  `permissive=1` in the AVC denials. LK does **not** reject the cmdline. That earlier claim was a
  misreading of `lk_crash`.
- **ramoops and pstore, in any form.** There is no ramoops DTB node, and the expdb pstore slot holds
  uninitialized noise. A DRAM capture is impossible, because any preloader session retrains DRAM.
- **A working adb shell in recovery.** adbd is not in the six domains that have
  `process:setcurrent`.
- **Reading the console of a hung boot from expdb.** Only a self-reboot or an abnormal boot gets
  flushed.

## Misreadings to not repeat

- **`0e8d:20ff` is the KPOC charger gadget of the vendor.** It is not evidence of Android userspace.
  `firmware/vendor_a.img` at offset 19920018 holds `### HID for KPOC ###`, idProduct `0x20FF` and
  `hid.gs0`. Every conclusion that sessions 4 and 5 built on it is void.
- **`0e8d:201c` does not mean fastboot.** A booted Android with adb enabled uses the same ID. See
  [02-device.md](02-device.md).
- **Vendor-side `usb.config` and `ro.debuggable` patching is pointless.** The GSI already sets all
  of them, and adbd starts from `on boot`, which is far past the point where the boot died.
- **`/metadata` is the partition `md_udc`.** The partition with the literal name `metadata` appears
  in no fstab. An early session erased the wrong one.
- **`Wrote X with sector count N` is not verification.** It reports the size of the partition, not
  the size of the payload.
- **"Blanking vbmeta_system helped" is confounded.** That trial also reverted vendor, and the `20ff`
  that it cited was a charging-mode boot. It produced no information.

## The backups in `backup/` are truncated

> **CAUTION: Do not restore anything from the `backup/` directory.** Most files are truncated, and
> some hold the data of the next partition.

The bulk backup script (since deleted) used a comma-separated partition list. That list pulled
exactly 8,388,608 bytes from the start offset of each partition, regardless of its length. Small
partitions therefore over-ran into the next one. The bytes at `0x80000` and later in
`backup/para.bin` are literally the bytes at offset 0 of `backup/expdb.bin`.

The file `logs/backup_run.log` prints correct sector counts, so **the log looks correct while the
files are wrong**.

| | |
|---|---|
| **Truncated. Do NOT restore.** | `nvram` `nvdata` `nvcfg` `metadata` `md1img_a/b` `otp` `gz_a/b` `flashinfo` `vbmeta_vendor_a/b` `protect2` `boot_b` `vendor_boot_b` `expdb` |
| **Never read at all** | `md_udc` (captured separately later) `items` `cam_vpu1/2/3_a+b` `userdata` |
| **Complete and trustworthy** | `boot_a_full.bin` `vendor_boot_a_verify.bin` `super.bin` `gpt.bin` `expdb_fresh*.bin` |

To read a partition correctly, take one partition per invocation.
`./scripts/mtk-read.sh <name> <file>` is proven to read the full length, and
`./scripts/mtk-read.sh <offset> <length> <file>` reads a raw range.

The verified full-flash backup in [06-gsi-install-runbook.md](06-gsi-install-runbook.md) §11
supersedes all of this. It does not have this defect.

## Search exhausted

No downloadable full ROM exists for `tb8788p1_64_wifi_k419`, MUSTMAX TZM11 Pro, ZYB ZPD1202 or
Chuwi HiPad Plus. The TWRP trees from Tonyha7, Jorfei8 and pola125 hold only dtbo, kernel and dtb
files. They hold **no `vendor_boot` image and no stock `system` image**. A stock restore is not
achievable, and the realistic target is a working GSI.

## Retired by the session-13 root cause

The tablet boots. One unlabeled file (`/vendor/etc/fstab.mt8788`) explains everything, and direct
observation on the booted device now disproves these long-running theories:

| Theory | Reality |
|---|---|
| "The TrustKernel TEE is broken, RPMB fails, and the keymaster TA will not load" (session 6, 18a) | **Not the boot blocker, and only conditionally true.** On Android 13 the keymaster HAL registers normally and serves from pid 768, and the TEE logs no Root-of-Trust error. The TEE refuses only when a client asks it for a key bound to the Root of Trust. Android 12 and 13 never do that on a boot-critical path. Android 14 does, and then keymaster fails to register and system_server dies. See [04-findings.md](04-findings.md) §4. |
| "hwservicemanager never becomes ready" (sessions 12-13) | **False.** `hwservicemanager.ready` is true. The `wait_for_prop` of the vendor in late-fs clears on its own. |
| "No HALs can come up on this stack" | **False.** hwcomposer composites at about 21 fps, and the display works. |
| "`checkpoint=block` is the blocker for `mount_all --late`" | Same root cause. Checkpointing calls the `IBootControl` that was dead. |
| "The boot needs SELinux permissive" | It never needed it. The problem was the label on one file, not the policy. |
| "`update_verifier` proves that the boot_control HAL is unfixable" | It proved that the HAL was **broken**, which was true, for a reason that turned out to be fixable. |

**Consequence:** the odsign `setprop` bypass, the commented-out vendor waits, the stripped fstab
flags and the removed `update_verifier` are all probably unnecessary now. They stay in place because
the device works. Revert them one at a time, and reboot after each one. Do not revert them in a
batch.
