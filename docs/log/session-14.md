# Log — session 14 (2026-08-30): Android 14 ruled out, LineageOS 20 lands

**Validity: CURRENT.** Distilled results in [../STATUS.md](../STATUS.md) and
[../04-findings.md](../04-findings.md) §4 (the Android 14 ceiling) and §5 (why the VNDK
reasoning that preceded it was wrong).

---

## Outcome

**LineageOS 20.0 / Android 13 / SDK 33 / patch 2025-09-05.** Boots in ~110 s, no crashes, recents
working. Android 14 proven impossible on this hardware.

## Preparation

- **Full verified backup taken first** — one contiguous read of `0x0..0x1bc000000` (6.94 GB),
  carved into 49 correctly-sized partition files. Proven correct by extracting the vendor region
  from the backup's `super` and confirming it byte-identical to `work/vendor_or0.img`. The old
  `backup/` directory is truncated garbage; see [../06-gsi-install-runbook.md](../06-gsi-install-runbook.md) §11.
- **git initialised** — docs, scripts and a binary manifest tracked; 47 GB of images excluded.
- **17 GB of superseded debug images pruned.**

## The Android 14 attempt, in order

1. **vndklite variant — broken image.** Ships no `com.android.runtime.apex`, so init cannot find
   `linkerconfig`. Bootloops instantly. Not a device problem; do not use vndklite here.
2. **Main LOS 21 image — boots far.** 54 HALs served, SurfaceFlinger/zygote/vold/adb all up.
   **VNDK v31 absence turned out to be a complete non-issue** — linkerconfig falls back
   permissively. Two rounds of research had been spent worrying about it.
3. **system_server crash loop.** `KEYMINT_NOT_CONFIGURED` → traced through keystore2 → keymaster
   HAL never registering → **the TEE rejecting the Root of Trust**.
4. **Filled the empty ROT properties** via boot cmdline (`vbmeta.device_state`, `.digest`,
   `.avb_version`, `veritymode`). Properties took effect; TEE still refused. **Therefore the TEE
   validates digest content**, and no correct value exists for modified unsigned images.
5. **Spoofed `verifiedbootstate=green` + `device_state=locked`.** Device booted straight to
   fastboot — first-stage init rejects a "verified/locked" claim the vbmeta contradicts. Reverted.
6. **Custom AVB key enrolment investigated** (the "add a key to BIOS" idea). LK has the machinery
   (`oem_avb_key`, `avb_hal_verify_public_key`) but `avb_custom_key` is unsupported and the
   `oemkeystore` partition is absent from this GPT. Would also require locking the bootloader.
   Abandoned.
7. **Dex-patching `services.jar`** to delete the requirement — feasible (apktool available,
   `services.jar` is not dexpreopted) but rejected on cost/benefit: keystore stays dead underneath.

**Conclusion:** Android 14 added `migrateUserToSpWithBoundKeys`, verified by `strings` on
`services.jar` (present in A14, absent in A12 and A13). The TEE will not issue that key. Unfixable.

## Landing Android 13

- LOS 20 main image fits `system_a` (2,244,476,928 of 2,427,691,008).
- First boot crash-looped on `Can't downgrade database from version 20 to 19` — the LineageOS
  settings DB written by our A14 detour. **`/data` wipe from recovery fixed it.**
- `adb root` was unavailable to fix it surgically: LineageOS gates it behind a Developer Options
  toggle stored in `/data`.

## Operational lessons added this session

- **`lsusb` is not installed on this machine.** It prints nothing and exits 0, which reads as "no
  device". Use `/sys/bus/usb/devices/*/idVendor`. This caused two misdiagnoses.
- **The udev rule was missing again** and caused every handshake failure for over an hour. It is
  step 0 of the access doc for exactly this reason; check it at the FIRST failure.
- **Battery depletion presents as a mid-write disconnect** with degraded throughput
  (6 MB/s vs the usual 9-11), then the device enters KPOC charging mode on its own.
- **mtkclient can crash during DA upload** (`struct.error: unpack requires a buffer of 12 bytes`)
  without writing anything. Check for a `Wrote` line before assuming damage.
- `dd ... bs=1M count=N iflag=count_bytes` means **N bytes**, not N MiB. This silently produced a
  2 KB image padded with zeros that looked plausible until `e2fsck` was run.

## Analytical lesson

Three conclusions were stated confidently and were wrong: "VNDK is the blocker", "the build omitted
the km_compat translator", "keystore2 dropped legacy support". Each was the first plausible story,
asserted without checking a binary that was already on disk. The user pushed back; the correct
answer took four commands. **Check the artefact before naming a cause.**
