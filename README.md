# Cwowdefu P12W — a bricked MediaTek tablet with no stock firmware

> [!NOTE]
> I vibe coded this. It works for me. I do not support it.

The previous owner bricked this tablet in 2023. They erased partitions in fastboot during a root
attempt, and they made no backup. No stock firmware for this board exists online. The TWRP trees
for related devices hold no `system` image and no `vendor_boot` image.

**The tablet now runs LineageOS 20 (Android 13).** It boots a generic system image on top of the
salvaged vendor partition. Every flash operation uses the MediaTek BROM protocol and
[mtkclient](https://github.com/bkerler/mtkclient).

```
lineage_arm64_bvS/tdgsi_arm64_ab:13/TQ3A.230901.001/eng.crossg.20251022.010205:userdebug/test-keys
Android 13 · SDK 33 · security patch 2025-09-05 · boot time ~110 s · 0 system_server crashes
```

This repository is the engineering record. It holds what was tried, what worked, what was
disproven, and a runbook that installs a GSI from zero.

---

## The two findings that mattered

### 1. One missing SELinux label cost twelve sessions

The file `/vendor/etc/fstab.mt8788` had the label `u:object_r:unlabeled:s0`. An earlier repair
rewrote that file with `debugfs write`. That command deletes extended attributes without a warning.

The boot then hung, and no component wrote an error:

```
fstab unlabeled → boot_control HAL cannot read it → the HAL never registers
  → vold blocks forever in cp_needsCheckpoint() → vold holds its lock
  → StorageManagerService.connectVold() never returns
  → system_server parks → sys.boot_completed stays unset → the boot animation loops
```

Every process in this chain stays alive and looks healthy. Each one waits for the process below it.
One `chcon` command corrected it on the running device, with no reflash and no reboot.

### 2. Android 13 is a hard ceiling, and the TEE is the reason

Android 14 binds the lockscreen synthetic password to a Keystore key. The method is
`migrateUserToSpWithBoundKeys`. It is present in the `services.jar` of Android 14 and absent from
the `services.jar` of Android 12 and Android 13.

The TrustKernel TEE in this tablet refuses to issue that key. The bootloader is unlocked and AVB is
disabled, so the Root of Trust that the TEE receives is unverifiable:

```
(on Android 14 only)
TEE: "Invalid Root of Trust. Device might be compromised" → keymaster fails to register
  → keystore2 has no KeyMint → KEYMINT_NOT_CONFIGURED
  → LockSettingsService throws → FATAL EXCEPTION IN SYSTEM PROCESS → permanent crash loop
```

The refusal is conditional, not constant. Android 12 and Android 13 never ask for that key on a
boot-critical path. On the running Android 13 device, keymaster registers normally from pid 768 and
the TEE logs no Root-of-Trust error at all.
Every workaround was tried, and [docs/04-findings.md](docs/04-findings.md) §4 records each one. A
custom AVB key is not possible, because this device has no `oemkeystore` partition in its GPT.

---

## Hardware status

| Works | Does not work |
|---|---|
| Wi-Fi, Bluetooth, USB OTG | **Audio output** — it never worked, in any form |
| Microphone, camera capture | Gyroscope, compass, light, proximity — no kernel drivers |
| Hardware video decode | Vibration — the motor is present, but no HAL registers |
| Touch, display, gestures, recents | Double-tap to wake — no driver support |
| Auto-rotate, brightness, battery | Camera rotation and autofocus — inside the closed MTK HAL |

Every item in the right column needs MediaTek source code for this board. That source code is not
public.

Audio output was traced through every layer that software can reach: the framework, the audio
policy, the HAL, the kernel mixer, and a direct `tinyplay` write to the PCM device with both
amplifiers on. All layers stayed silent. The fault is in the analog output stage or in the external
amplifier.

---

## Where to look

| File | Question it answers |
|---|---|
| **[docs/STATUS.md](docs/STATUS.md)** | What is the state now, what is flashed, and how do I roll back? |
| **[docs/06-gsi-install-runbook.md](docs/06-gsi-install-runbook.md)** | **How do I install a GSI on this tablet from zero?** §3a covers where every image comes from, including the ones you must build. |
| [docs/01-access.md](docs/01-access.md) | How do I reach the hardware without damage? |
| [docs/02-device.md](docs/02-device.md) | What are the offsets, the layout, and the brick forensics? |
| [docs/03-observability.md](docs/03-observability.md) | How do I debug a device with no adb and no serial console? |
| [docs/04-findings.md](docs/04-findings.md) | What is true, and what is the evidence? |
| [docs/05-eliminated.md](docs/05-eliminated.md) | What is ruled out, and what ruled it out? |
| [docs/log/](docs/log/) | What happened in each session? |

The two groups of documents are different on purpose. The numbered documents are rewritten in place
and state what is true now. The files in `docs/log/` are append-only and record what was tried,
including the wrong turns. If the two groups disagree, the numbered documents are correct.

## Scripts

```
scripts/mtk-read.sh         read a partition or a raw offset  (listen-first)
scripts/mtk-write.sh        write a partition or a raw offset (listen-first)
scripts/watch-usb-modes.sh  show which mode the device booted into
scripts/carve-backup.sh     split the full-flash backup into per-partition files
scripts/make-manifest.sh    regenerate BINARY-MANIFEST.md
```

The MediaTek preloader accepts a handshake only in the first ~2 s after power-on. Every tool must
listen before the device appears. The read script and the write script wait for an unplug, arm
themselves, and then tell you to replug.

This repository holds no disk images, because they total about 58 GB.
[BINARY-MANIFEST.md](BINARY-MANIFEST.md) records each one by path, size and checksum.

## Requirements

Nothing is installed globally. All tools come from Nix:

```bash
nix shell nixpkgs#mtkclient nixpkgs#android-tools
```

A udev rule for `0e8d:*` is also necessary, and it does not survive a reboot of the host machine. It
is step 0 of [docs/01-access.md](docs/01-access.md). One session skipped it and lost more than an
hour to handshake failures.

## Warnings

> **CAUTION: Never write `nvram`, `nvdata`, `nvcfg`, `proinfo`, `protect1`, `protect2`, `seccfg` or
> `otp`.** These partitions hold per-unit calibration data: the Wi-Fi and Bluetooth MAC addresses,
> the touch panel data, and the serial number. Nothing can regenerate them, and no donor image
> works.

> **CAUTION: `debugfs write` deletes SELinux labels without a warning.** Before you overwrite a
> file, read its own label with `ea_get`. After you write the file, restore the label with `ea_set`.
> This error caused the twelve-session boot hang.

> **CAUTION: Do not edit `/vendor` on the running device.** The partition is 100% full, with about
> 1.8 MB of slack and 15 free inodes. One `sed -i` command truncated `build.prop` to 0 bytes.

## Credit

[mtkclient](https://github.com/bkerler/mtkclient) by bkerler made this work possible. The system
image is the [`lineage-20-td`](https://sourceforge.net/projects/andyyan-gsi/) build by AndyYan.
