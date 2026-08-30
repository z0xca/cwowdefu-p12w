# Cwowdefu P12W — unbricking a MediaTek tablet with no stock firmware

A **Cwowdefu P12W** (MediaTek MT8183, board `tb8788p1_64_wifi_k419`) was bricked in 2023 when its
previous owner erased partitions in fastboot during a root attempt. No backup was taken. No stock
firmware for this board exists anywhere online, and none of the TWRP trees for related devices
contain a `system` or `vendor_boot` image.

**It now runs LineageOS 20 / Android 13,** booted from a generic system image over a salvaged vendor
partition, flashed entirely over the MediaTek BROM protocol with [mtkclient](https://github.com/bkerler/mtkclient).

```
lineage_arm64_bvS/tdgsi_arm64_ab:13/TQ3A.230901.001/eng.crossg.20251022.010205:userdebug/test-keys
Android 13 · SDK 33 · security patch 2025-09-05 · boots in ~110 s · zero system_server crashes
```

This repository is the full engineering record: what was tried, what worked, what was disproven, and
a from-zero runbook so the next person does not spend fourteen sessions on it.

---

## The two findings that mattered

**1. One missing SELinux label cost twelve sessions.**

`/vendor/etc/fstab.mt8788` was `u:object_r:unlabeled:s0`. An earlier repair had rewritten it with
`debugfs write`, which silently drops extended attributes. The consequence was a boot that hung with
no error message anywhere:

```
fstab unlabeled → boot_control HAL cannot read it → HAL never registers
  → vold blocks forever in cp_needsCheckpoint() → holds its lock
  → StorageManagerService.connectVold() never returns
  → system_server parks → sys.boot_completed never set → boot animation loops
```

One `chcon` fixed it live, with no reflash and no reboot.

**2. Android 13 is a hard ceiling, and the reason is the TEE.**

Android 14 requires the lockscreen synthetic password to be bound to a Keystore key
(`migrateUserToSpWithBoundKeys`, present in A14's `services.jar` and absent from A12's and A13's).
This device's TrustKernel TEE refuses to issue that key, because the bootloader is unlocked with AVB
disabled, so the Root of Trust it receives is unverifiable:

```
TEE: "Invalid Root of Trust. Device might be compromised" → keymaster never registers
  → keystore2 has no KeyMint → KEYMINT_NOT_CONFIGURED
  → LockSettingsService throws → FATAL EXCEPTION IN SYSTEM PROCESS → permanent crash loop
```

A12 and A13 ask for the same key, tolerate the refusal, and carry on. A14 does not. Every workaround
was tried and is documented, including custom AVB key enrolment — the `oemkeystore` partition does
not exist in this device's GPT.

---

## Hardware status

| Works | Does not work |
|---|---|
| Wi-Fi, Bluetooth, USB OTG | **Audio output** — never worked in any form |
| Microphone, camera capture | Gyroscope, compass, light, proximity — no kernel drivers |
| Hardware video decode | Vibration — motor present, no HAL registered |
| Touch, display, gestures, recents | Double-tap to wake — no driver support |
| Auto-rotate, brightness, battery | Camera rotation and autofocus — inside the closed MTK HAL |

Everything in the right column needs MediaTek source for this board, which does not exist publicly.
Audio output was chased through every reachable layer — framework, audio policy, HAL, kernel mixer,
and a direct `tinyplay` to the PCM device with the amplifiers forced on — and stayed silent at all
of them. The fault is in the analog stage or the external amplifier.

---

## Where to look

| | |
|---|---|
| **[docs/STATUS.md](docs/STATUS.md)** | Current state, what is flashed, how to roll back |
| **[docs/06-gsi-install-runbook.md](docs/06-gsi-install-runbook.md)** | **Install a GSI on this tablet from zero** |
| [docs/01-access.md](docs/01-access.md) | Talking to the hardware without breaking it |
| [docs/02-device.md](docs/02-device.md) | Offsets, partition layout, brick forensics |
| [docs/03-observability.md](docs/03-observability.md) | Debugging a device with no adb and no serial console |
| [docs/04-findings.md](docs/04-findings.md) | Everything established as true, with evidence |
| [docs/05-eliminated.md](docs/05-eliminated.md) | Everything ruled out, and what killed it |
| [docs/log/](docs/log/) | Chronological session history |

`docs/` and `docs/log/` differ on purpose. The numbered docs are **rewritten in place** and describe
what is true now. `docs/log/` is **append-only** and records what was tried, wrong turns included.
If they disagree, the numbered docs win.

## Scripts

```
scripts/mtk-read.sh        read a partition or raw offset  (listen-first)
scripts/mtk-write.sh       write a partition or raw offset (listen-first)
scripts/watch-usb-modes.sh identify which mode the device booted into
scripts/carve-backup.sh    split the full-flash backup into per-partition files
scripts/make-manifest.sh   regenerate BINARY-MANIFEST.md
```

The MediaTek preloader only accepts a handshake in roughly the first two seconds after power-on, so
every tool has to be **listening before the device appears**. The read and write scripts wait for an
unplug, arm themselves, and then tell you to replug.

Disk images are not in this repository — they total about 58 GB. [BINARY-MANIFEST.md](BINARY-MANIFEST.md)
records every one by path, size and checksum.

## Requirements

No tools are installed globally; everything runs through Nix:

```bash
nix shell nixpkgs#mtkclient nixpkgs#android-tools
```

A udev rule for `0e8d:*` is required and does not survive a reboot on this machine. It is step 0 of
[docs/01-access.md](docs/01-access.md), and skipping it once cost over an hour of handshake failures.

## Warnings

> **CAUTION: never write `nvram`, `nvdata`, `nvcfg`, `proinfo`, `protect1`, `protect2`, `seccfg` or
> `otp`.** They hold per-unit calibration — Wi-Fi/Bluetooth MAC addresses, touch panel data, the
> serial number. Nothing regenerates them, and no donor image will work.

> **CAUTION: `debugfs write` silently destroys SELinux labels.** Capture the file's own label with
> `ea_get` before overwriting, and restore it with `ea_set` afterwards. This is the mistake that
> caused the twelve-session boot hang.

Do not edit `/vendor` on the running device. It is 100% full — about 1.8 MB of slack and 15 free
inodes — and a `sed -i` truncated `build.prop` to zero bytes.

## Credit

[mtkclient](https://github.com/bkerler/mtkclient) by bkerler is the reason any of this was possible.
The GSI is [AndyYan's `lineage-20-td`](https://sourceforge.net/projects/andyyan-gsi/) build.
