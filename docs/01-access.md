# 01 — Hardware access protocol

**Read this before touching the device, every session.** Every rule here was paid for with hours.

## Pre-flight: the udev rule dies on every laptop reboot

`/run` is tmpfs, so the rule evaporates. Symptom: the kernel enumerates the device fine and you can
see it in `/sys`, but mtkclient loops `Handshake failed, retrying` forever — it cannot claim the
interface as non-root.

```bash
ls /run/udev/rules.d/99-mtk.rules
```

If missing, **the human must run this** — the agent's bash cannot become root (no_new_privs sandbox):

```bash
sudo sh -c 'mkdir -p /run/udev/rules.d && echo "SUBSYSTEM==\"usb\", ATTR{idVendor}==\"0e8d\", MODE=\"0666\", TAG+=\"uaccess\"" > /run/udev/rules.d/99-mtk.rules && udevadm control --reload-rules && udevadm trigger'
```

## The five rules

1. **Listen first, always.** Start the `mtk` command *before* plugging the device in. If the device
   enumerates first, DA-boot commands (`printgpt`, `r`, `w`, `rl`) exit immediately with
   `Please disconnect, start mtkclient and reconnect` and return rc=0. (`plstage`/`memread` are immune.)

2. **mtkclient must be fresh.** A successful run has **zero** handshake failures. Once it has
   retried and wedged, it never recovers. Kill it, start a new one, wait until it is listening, and
   *only then* do the button sequence.

3. **Never hold Power during a BROM/DA write.** The PMIC long-presses off at ~10-15 s and kills the
   write mid-flight — this corrupted `boot_a` once. Every large write died at exactly 10-15 s
   (`boot_a` @15.8%, vendor @3.3%, vendor @8.0%, all `Device disconnected`). Corroboration:
   `Long press shutdown` appears 100× in `expdb_fresh4.bin` and 589× in `expdb8.bin`.
   **BROM entry = VolUp+VolDown ONLY.**

4. **Plugging USB into a powered-off tablet boots KPOC charging mode, not Android.** In KPOC init
   runs `on charger` only. To boot Android: cable **out** → press Power → attach USB ~30 s after
   the logo appears. Verify any capture with `grep -ac kernel_charging_boot <expdb>`.

5. **LK refuses to flash on low battery** (`low power, need battery charging`). Check with
   `fastboot getvar battery-voltage` — want >4.0 V. Do not trust the on-screen percentage.

## Entry recipes

**Preloader window (easiest, proven end-to-end)**
1. Unplug USB.
2. Hold Power 15-20 s (full power-off).
3. Plug USB back in, **press no buttons** → enumerates as `0e8d:2000` for a few seconds.

Stale windows (>~1 min old) always fail handshake.

**BROM** — unplug, hold Power 20-30 s, then hold **VolUp+VolDown** (no Power) and plug USB, keep
holding 15-20 s. Security is fully disabled on this unit: SBC/SLA/DAA/MemReadAuth/MemWriteAuth/
Cmd0xC8 all false. HW code 0x788.

**Force off** — hold all three (VolUp+VolDown+Power) for 15+ s. VolUp+Power alone may not work.

**Fastboot** — force off → VolUp+Power → MTK text boot menu (VolUp cycles, VolDown selects) →
Fastboot Mode. `fastboot reboot fastboot` from there gets you fastbootd.

## mtkclient invocation

Use the wrappers — they handle the listen-first window described in rule 1:

```bash
./scripts/mtk-read.sh  <partition|offset length> <file>
./scripts/mtk-write.sh <partition|offset length> <file>
```

Both expand to the same thing, and the raw form is:

```bash
timeout N nix shell nixpkgs#mtkclient --command sh -c 'cd <project root> && mtk <cmd> --preloader firmware/preloader_gfh.bin'
```

Always pass `--preloader firmware/preloader_gfh.bin` (the device's own SRAM-dumped preloader; it
supplies the EMI/DRAM config for UFS). Automatic preloader matching is eMMC-only and never works
here. Always run with cwd = project root, so the relative paths resolve.

Reads run ~30 MB/s (6 GB super ≈ 4 min). The DA session stays alive as long as USB stays plugged;
when the client exits, the tablet reboots.

`mtk w` needs the exact partition name (`boot_a`, not `boot`). `Wrote X with sector count N` reports
the **partition** size, not the payload — it is not verification.

## Shell gotchas on this machine

- zsh: never use bare `===` in echo/strings (parsed as a command). Use `---`.
- `python3`, `node`, `perl`, `debugfs` and `e2fsck` **are** on PATH. `jq`, `file`, `xxd` and
  `lsusb` are **not** — use `od -An -tx1` in place of `xxd`, and sysfs in place of `lsusb`.
- **`lsusb` prints nothing and exits 0** when absent, which reads as "no device attached". This
  caused two misdiagnoses. Detect the device through `/sys/bus/usb/devices/*/idVendor` instead —
  `scripts/lib-usb.sh` does exactly that.
- **`pkill -f '<pattern>'` matches your own shell command line** and kills your own session
  mid-command (exit 144). This has happened three times. Use the bracket trick:
  `pkill -f '[m]tk-wrapped'`, and split kill/launch into separate calls.
- Tools come from `nix shell nixpkgs#...` — nothing is installed on this machine.

## *** Editing Android images with debugfs — the label rule ***

**`debugfs write` does NOT preserve extended attributes.** A file written into a vendor/system image
lands with no `security.selinux` xattr, which SELinux treats as `u:object_r:unlabeled:s0`. Every
domain is then denied access to it, and the failure surfaces far from the cause — as a HAL that
never registers, a service that hangs, a boot that loops.

This bug cost this project seven sessions. See [04-findings.md](04-findings.md).

**Always, for every file you write:**

```bash
debugfs -w -R "write <src> /etc/<file>" $IMG
debugfs -w -R "sif /etc/<file> mode 0100644" $IMG
debugfs -w -R "sif /etc/<file> uid 0" $IMG
debugfs -w -R "sif /etc/<file> gid 0" $IMG
debugfs -w -R "ea_set -f work/vlabel.bin /etc/<file> security.selinux" $IMG
```

**Before overwriting, capture the file's own label rather than assuming one:**

```bash
debugfs -R "ea_get -f /tmp/lbl.bin <path> security.selinux" $IMG
```

**Always verify before flashing:**

```bash
debugfs -R "ea_list <path>" $IMG        # must print security.selinux (N) = "u:object_r:..."
```

Label values include a **trailing NUL** and the byte count reflects it —
`u:object_r:vendor_configs_file:s0` is 34 bytes, `u:object_r:system_file:s0` is 26. Never type the
value; copy it from an existing file with `ea_get -f` / `ea_set -f`.

`work/vlabel.bin` holds the `vendor_configs_file` label for reuse.

**Audit an image for unlabeled files after any edit session** — one missed file is enough:

```bash
debugfs -R "ea_list /etc/<file>" $IMG
```

On a running device the equivalent check and fix are:

```bash
adb shell ls -Z /vendor/etc/
adb root && adb shell mount -o rw,remount /vendor
adb shell chcon u:object_r:vendor_configs_file:s0 /vendor/etc/<file>
```
