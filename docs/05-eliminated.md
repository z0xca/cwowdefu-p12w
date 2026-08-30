# 05 — Settled: do not redo these

Every entry cost real time. Each has the evidence that killed it. **Check this file before proposing
anything.**

## Hypotheses eliminated with evidence

| Hypothesis | Verdict and evidence |
|---|---|
| super metadata corrupt | **NO.** Live metadata read (`mtk ro 0x3c000000 0x800000`), lpdump clean: v10.2, `virtual_ab_device`, `system_a` = 4741584 sectors @2048 = exactly the GSI size. Mappable and consistent. |
| GSI image bad | **NO.** `work/gsi_earlyadb.img` is e2fsck-clean, sepolicy patch present, size exact, and the on-device read-back of the first 16 MB matched the source byte-for-byte. |
| Stale Virtual A/B snapshots in `/metadata` | **NO.** `md_udc` read and inspected: valid ext4, 36 files, `/ota/snapshots` **empty**. |
| `/metadata` corrupt | **NO.** `e2fsck -fy` recovers the journal, 0 errors. |
| Missing `e2fsck` binary | **NO.** Present in both ramdisk locations. fs_mgr mounts anyway. |
| `product` first-stage mount failing | Removed it. **No change.** |
| AVB on `system` | Stripped `avb=`/`avb_keys=`. **No change.** |
| SurfaceFlinger / HWC deadlock | **REFUTED.** Death is ~13 s earlier. |
| Second-stage init not running | **REFUTED** by session 12 markers — it completes four stages. |
| Stall is before `on post-fs` | **REFUTED** — `MARK_4_postfs` fires, and the BCB reason proved `post-fs-data` was once reached. |

## Approaches that cannot work on this hardware

- **Any bootconfig-based image.** bootconfig needs kernel ≥5.6; this is 4.19.191. Completely inert.
- **SELinux permissive, in any form.** The boot ramdisk has `ro.build.type=user`, so permissive can
  never be enabled here. `androidboot.selinux=permissive` in the cmdline does not produce
  `permissive=1` in AVC denials. (LK does *not* reject the cmdline — that earlier claim was
  `lk_crash` being misread.)
- **ramoops / pstore, in any form.** No ramoops DTB node; the expdb pstore slot is uninitialised
  noise. DRAM capture is impossible because any preloader session retrains DRAM.
- **Fixing recovery adb shell.** adbd is not in the six domains granted `process:setcurrent`.
- **Reading a hung boot's console from expdb.** Only self-reboots and abnormal boots get flushed.

## Misreadings to not repeat

- **`0e8d:20ff` is the vendor's KPOC charger gadget**, not evidence of Android userspace.
  (`firmware/vendor_a.img` @19920018: `### HID for KPOC ###`, idProduct `0x20FF`, `hid.gs0`.)
  Every conclusion built on it in sessions 4-5 is void.
- **Vendor-side `usb.config` / `ro.debuggable` patching is pointless.** The GSI already sets all of
  them, and adbd starts from `on boot` — far past where the boot dies.
- **`/metadata` is `md_udc`.** The partition named `metadata` appears in no fstab. An early session
  erased the wrong one.
- **"Wrote X with sector count N" is not verification** — it reports the partition size, not the payload.
- **`blanking vbmeta_system helped`** — confounded. That trial also reverted vendor, and the `20ff`
  it cited was a charging-mode boot. No information was obtained.

## ⚠ The backups in `backup/` are truncated

The bulk backup script (since deleted) used a comma-separated partition list, which pulled exactly
**8,388,608 bytes from each partition's start offset regardless of length**. Small partitions
over-ran into the next one — `backup/para.bin` bytes `0x80000`+ are literally `backup/expdb.bin`
bytes 0+. `logs/backup_run.log` prints correct sector counts, so **the log looks fine while the
files are wrong**.

| | |
|---|---|
| **Truncated (do NOT restore)** | `nvram` `nvdata` `nvcfg` `metadata` `md1img_a/b` `otp` `gz_a/b` `flashinfo` `vbmeta_vendor_a/b` `protect2` `boot_b` `vendor_boot_b` `expdb` |
| **Never read at all** | `md_udc` (now captured separately) `items` `cam_vpu1/2/3_a+b` `userdata` |
| **Complete and trustworthy** | `boot_a_full.bin` `vendor_boot_a_verify.bin` `super.bin` `gpt.bin` `expdb_fresh*.bin` |

To re-read correctly, take one partition per invocation — `./scripts/mtk-read.sh <name> <file>` is
proven full-length, or `./scripts/mtk-read.sh <offset> <length> <file>` for a raw range.

This is superseded in practice by the verified full-flash backup in
[06-gsi-install-runbook.md](06-gsi-install-runbook.md) §11, which does not have this defect.

## Search exhausted

No downloadable full ROM exists for `tb8788p1_64_wifi_k419`, MUSTMAX TZM11 Pro, ZYB ZPD1202, or
Chuwi HiPad Plus. The TWRP trees (Tonyha7, Jorfei8, pola125) hold only dtbo/kernel/dtb — **no
`vendor_boot` images, no stock `system`**. Stock restore is not achievable; the realistic target is
a working GSI.

## Retired by the session-13 root cause

The tablet boots. One unlabeled file (`/vendor/etc/fstab.mt8788`) explained everything, and these
long-running theories are now **disproven by direct observation on the booted device**:

| Theory | Reality |
|---|---|
| "The TrustKernel TEE is broken; RPMB fails; the keymaster TA won't load" (session 6, 18a) | **Not the boot blocker — but NOT disproven either.** Session 13 retired this on the strength of `init.svc.vendor.keymaster-4-1-trustkernel = running`. Running is not the same as *registered*: the HAL never registers with hwservicemanager, because the TEE rejects the Root of Trust. Harmless on A12/A13, fatal on A14. See [04-findings.md](04-findings.md) §4. |
| "hwservicemanager never becomes ready" (sessions 12-13) | **False.** `hwservicemanager.ready = true`. Vendor's `wait_for_prop` in late-fs would have cleared on its own. |
| "No HALs can come up on this stack" | **False.** hwcomposer composites at ~21 fps; the display works. |
| "`checkpoint=block` is the `mount_all --late` blocker" | Same root cause — checkpointing calls the `IBootControl` that was dead. |
| "The boot needs SELinux permissive" | Never needed. The problem was one file's label, not the policy. |
| "`update_verifier` proves the boot_control HAL is unfixable" | It proved the HAL was **broken**, which was true — for a fixable reason. |

**Consequence:** the odsign `setprop` bypass, the commented-out vendor waits, the stripped fstab
flags, and the removed `update_verifier` are all probably unnecessary now. They are still in place
because the device works. Revert them **one at a time, with a reboot after each** — not in a batch.
