# Cwowdefu P12W unbrick — documentation

A MediaTek MT8183 tablet (board `tb8788p1_64_wifi_k419`, UFS, A/B, Android 12 vendor, bootloader
unlocked) bricked by erasing partitions in fastboot during a root attempt. It now runs LineageOS 20
/ Android 13.

Project overview and hardware status: [../README.md](../README.md).

## Read in this order

| File | Question it answers |
|---|---|
| **[STATUS.md](STATUS.md)** | What is the state right now and what is the next action? |
| [01-access.md](01-access.md) | How do I touch the hardware without breaking it? |
| [02-device.md](02-device.md) | What are the addresses, sizes, names, and artifacts? |
| [03-observability.md](03-observability.md) | How do I get information off a device with no adb and no console? |
| [04-findings.md](04-findings.md) | What is actually true about the failure? |
| [05-eliminated.md](05-eliminated.md) | What has already been ruled out, and why? |
| **[06-gsi-install-runbook.md](06-gsi-install-runbook.md)** | **How do I install a GSI on this tablet from zero?** |
| [log/](log/) | Chronological session history — evidence detail only. |

**If a log file contradicts `04-findings.md` or `05-eliminated.md`, the numbered docs win.**

Each log file opens with a validity header stating what in it still stands. Several sessions reached
confident conclusions that were later disproven; those are marked in place rather than deleted,
because the reasoning that produced them is the useful part.

## How these docs work

This project spent twelve sessions as a single append-only file, which meant a third of it was
refuted by later sections and every reader had to replay the correction chain. The split exists to
prevent that:

- **`STATUS.md` and the numbered docs are rewritten in place.** They describe what is true *now*.
  When something is disproven, edit or delete it — do not append a correction below it.
- **`log/` is append-only and never edited.** One file per session. It is the evidence trail and the
  record of what was tried, including the wrong turns. Each file opens with a validity header
  saying what in it still stands.
- **New session → new `log/session-NN.md`, then fold anything durable up into the numbered docs.**
  If a finding only exists in the log, it will be missed.

Every log file up to session 12 came from the original single append-only `HANDOFF.md`, split
verbatim (byte-identical — nothing was lost or rewritten). That file is gone; the split replaced it.

## Practical conventions

- Never install tools. Use `nix shell nixpkgs#mtkclient` / `nixpkgs#android-tools`.
- Device reads and writes go through `../scripts/mtk-read.sh` and `../scripts/mtk-write.sh`, which
  handle the listen-first handshake. Raw `mtk` invocations in these docs are equivalent.
- The agent's bash cannot become root. Anything needing `sudo` — the udev rule, `adb start-server` —
  must be handed to the human as a copy-pasteable command.
- Never touch `nvram`, `nvdata`, `nvcfg`, `proinfo`, `protect*`, `seccfg`, `otp`.
