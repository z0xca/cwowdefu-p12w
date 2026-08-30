# Cwowdefu P12W unbrick — documentation

This tablet uses a MediaTek MT8183 SoC on board `tb8788p1_64_wifi_k419`, with UFS storage, A/B
slots, an Android 12 vendor partition, and an unlocked bootloader. A fastboot erase during a root
attempt bricked it. It now runs LineageOS 20 (Android 13).

For the project overview and the hardware status, read [../README.md](../README.md).

## Read in this order

| File | Question it answers |
|---|---|
| **[STATUS.md](STATUS.md)** | What is the state now, and what is the next action? |
| [01-access.md](01-access.md) | How do I reach the hardware without damage? |
| [02-device.md](02-device.md) | What are the addresses, sizes, names and artifacts? |
| [03-observability.md](03-observability.md) | How do I get information off a device with no adb and no console? |
| [04-findings.md](04-findings.md) | What is true about the failure? |
| [05-eliminated.md](05-eliminated.md) | What is ruled out, and why? |
| **[06-gsi-install-runbook.md](06-gsi-install-runbook.md)** | **How do I install a GSI on this tablet from zero?** |
| [log/](log/) | What happened in each session? Evidence detail only. |

**If a log file disagrees with `04-findings.md` or `05-eliminated.md`, the numbered documents are
correct.**

Each log file starts with a validity header. The header states which parts of that file are still
true. Several sessions reached confident conclusions that later evidence disproved. Those
conclusions are marked in place, not deleted, because the reasoning that produced them is the
useful part.

## How these documents work

This project spent twelve sessions as one append-only file. A third of that file was refuted by its
own later sections, and every reader had to replay the correction chain. The split prevents that
problem:

- **`STATUS.md` and the numbered documents are rewritten in place.** They describe what is true
  now. When evidence disproves something, edit it or delete it. Do not append a correction below
  it.
- **The files in `log/` are append-only and are never edited.** There is one file per session. They
  are the evidence trail and the record of what was tried, including the wrong turns.
- **Each new session gets a new `log/session-NN.md`.** Then fold anything durable up into the
  numbered documents. A finding that exists only in a log file will be missed.

Every log file up to session 12 came from the original append-only `HANDOFF.md`. The split was
verbatim and byte-identical, so nothing was lost or rewritten. That file no longer exists, because
the split replaced it.

## Conventions

- Never install tools. Use `nix shell nixpkgs#mtkclient` and `nix shell nixpkgs#android-tools`.
- Device reads and writes go through `../scripts/mtk-read.sh` and `../scripts/mtk-write.sh`. These
  scripts handle the listen-first handshake. The raw `mtk` commands in these documents do the same
  thing.
- The agent cannot become root, because its shell runs under `no_new_privs`. Any command that needs
  `sudo` must go to the human as copy-pasteable text. The udev rule and `adb start-server` are the
  two common cases.
- Never write `nvram`, `nvdata`, `nvcfg`, `proinfo`, `protect*`, `seccfg` or `otp`.
