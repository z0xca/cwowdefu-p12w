# 01 — Hardware access protocol

**Read this file before you touch the device, in every session.** Each rule here cost hours.

## Pre-flight: the udev rule dies on every host reboot

The directory `/run` is tmpfs, so the rule disappears. The symptom is misleading. The kernel enumerates the device correctly, and you can see it under
`/sys`. However mtkclient repeats `Handshake failed, retrying` forever. It cannot claim the
interface as a normal user.

Verify that the rule is present:

```bash
ls /run/udev/rules.d/99-mtk.rules
```

If the rule is absent, ask the human to run this command. The agent cannot become root, because its
shell runs under `no_new_privs`:

```bash
sudo sh -c 'mkdir -p /run/udev/rules.d && echo "SUBSYSTEM==\"usb\", ATTR{idVendor}==\"0e8d\", MODE=\"0666\", TAG+=\"uaccess\"" > /run/udev/rules.d/99-mtk.rules && udevadm control --reload-rules && udevadm trigger'
```

## The five rules

**1. Listen first, always.** Start the `mtk` command before you plug the device in. If the device
enumerates first, the DA-boot commands (`printgpt`, `r`, `w`, `rl`) exit at once with
`Please disconnect, start mtkclient and reconnect` and return rc=0. The commands `plstage` and
`memread` are not affected.

**2. mtkclient must be fresh.** A successful run has zero handshake failures. After mtkclient
retries and wedges, it never recovers. Kill it, start a new one, wait until it listens, and only
then press the buttons.

**3. Never hold Power during a BROM or DA write.**

> **CAUTION: The PMIC powers the device off during a long press, and this corrupts the write.**
> The device powers off after 10-15 s, and the write dies. This corrupted `boot_a` once.
>
> Every large write died at exactly 10-15 s: `boot_a` at 15.8%, `vendor` at 3.3%, and `vendor` at
> 8.0%. Each one ended with `Device disconnected`. The string `Long press shutdown` appears 100
> times in `expdb_fresh4.bin` and 589 times in `expdb8.bin`.
>
> **To enter BROM, use VolUp+VolDown only.**

**4. USB power alone boots KPOC charging mode, not Android.** In KPOC mode init runs `on charger`
only. To boot Android, remove the cable, press Power, and attach USB about 30 s after the logo
appears. To verify any capture, run `grep -ac kernel_charging_boot <expdb>`.

**5. LK refuses to flash on a low battery** and prints `low power, need battery charging`. Verify
the voltage with `fastboot getvar battery-voltage`. The value must be more than 4.0 V. Do not trust
the percentage on the screen.

## Entry recipes

**Preloader window.** This is the easiest method, and it is proven end to end.

1. Unplug USB.
2. Hold Power for 15-20 s. The device powers off completely.
3. Plug USB in again, and press no buttons.

The device then enumerates as `0e8d:2000` for a few seconds. A window older than about 1 min always
fails the handshake.

**BROM.** Unplug the cable. Hold Power for 20-30 s. Then hold VolUp+VolDown, press no other button,
plug USB in, and hold both keys for 15-20 s.

Security is fully disabled on this unit. SBC, SLA, DAA, MemReadAuth, MemWriteAuth and Cmd0xC8 are
all false. The HW code is 0x788.

**Force off.** Hold all three buttons (VolUp+VolDown+Power) for 15 s or more. VolUp+Power alone can
fail.

**Fastboot.** Force the device off. Press VolUp+Power to reach the MTK text boot menu. VolUp cycles
through the entries, and VolDown selects one. Select Fastboot Mode. From there,
`fastboot reboot fastboot` gives you fastbootd.

## mtkclient invocation

Use the wrapper scripts. They handle the listen-first window in rule 1:

```bash
./scripts/mtk-read.sh  <partition|offset length> <file>
./scripts/mtk-write.sh <partition|offset length> <file>
```

Both scripts expand to the raw form:

```bash
timeout N nix shell nixpkgs#mtkclient --command sh -c 'cd <project root> && mtk <cmd> --preloader firmware/preloader_gfh.bin'
```

Always pass `--preloader firmware/preloader_gfh.bin`. This file is the preloader of the device itself,
dumped from SRAM, and it supplies the EMI and DRAM configuration for UFS. Automatic preloader
matching works on eMMC only, so it never works here.

Always run with the project root as the working directory, so that the relative paths resolve.

Reads run at about 30 MB/s, so the 6 GB `super` partition takes about 4 min. Writes run at about
11 MB/s, so the 602 MB `vendor` partition takes about 60 s. The DA session stays alive while USB
stays plugged in. When the client exits, the tablet reboots.

The command `mtk w` needs the exact partition name, so use `boot_a` and not `boot`.

> **CAUTION: `Wrote X with sector count N` is not verification.** That line reports the size of the
> partition, not the size of the payload. To verify a write, read the data back.

## Shell notes for this machine

- In zsh, never put a bare `===` in an echo command or a string. zsh parses it as a command. Use
  `---` instead.
- `python3`, `node`, `perl`, `debugfs` and `e2fsck` are on PATH. `jq`, `file`, `xxd` and `lsusb` are
  not. Use `od -An -tx1` in place of `xxd`.
- **When `lsusb` is absent, it prints nothing and exits 0.** That result reads as "no device attached".
  This caused two wrong diagnoses. Detect the device through `/sys/bus/usb/devices/*/idVendor`
  instead. The file `scripts/lib-usb.sh` does this.
- `pkill -f '<pattern>'` also matches the command line of your own shell, and it kills your own
  session with exit code 144. This happened three times. Use the bracket trick, for example
  `pkill -f '[m]tk-wrapped'`, and put the kill and the launch in separate calls.
- All tools come from `nix shell nixpkgs#...`. Nothing is installed on this machine.

## Editing Android images with debugfs — the label rule

> **CAUTION: `debugfs write` does not preserve extended attributes.** A file that you write into a
> vendor image or a system image gets no `security.selinux` xattr. SELinux then treats it as
> `u:object_r:unlabeled:s0` and denies access to every domain.

The failure appears far from the cause. It shows as a HAL that never registers, a service that
hangs, or a boot that loops. This error cost this project seven sessions. See
[04-findings.md](04-findings.md).

For every file that you write, run all five commands:

```bash
debugfs -w -R "write <src> /etc/<file>" $IMG
debugfs -w -R "sif /etc/<file> mode 0100644" $IMG
debugfs -w -R "sif /etc/<file> uid 0" $IMG
debugfs -w -R "sif /etc/<file> gid 0" $IMG
debugfs -w -R "ea_set -f work/vlabel.bin /etc/<file> security.selinux" $IMG
```

Before you overwrite a file, read the label of that file. Do not assume a value:

```bash
debugfs -R "ea_get -f /tmp/lbl.bin <path> security.selinux" $IMG
```

Before you flash the image, verify the label:

```bash
debugfs -R "ea_list <path>" $IMG        # must print security.selinux (N) = "u:object_r:..."
```

A label value ends with a NUL byte, and the byte count includes it. The value
`u:object_r:vendor_configs_file:s0` is 34 bytes, and `u:object_r:system_file:s0` is 26 bytes. Never
type a label value. Copy it from an existing file with `ea_get -f` and `ea_set -f`. The file
`work/vlabel.bin` holds the `vendor_configs_file` label for reuse.

After any editing session, audit the image. One missed file is enough to hang the boot:

```bash
debugfs -R "ea_list /etc/<file>" $IMG
```

On a running device, the same audit and the fix are:

```bash
adb shell ls -Z /vendor/etc/
adb root && adb shell mount -o rw,remount /vendor
adb shell chcon u:object_r:vendor_configs_file:s0 /vendor/etc/<file>
```

> **CAUTION: Do not edit `/vendor` on the running device.** The partition is 100% full, with about
> 1.8 MB of slack and 15 free inodes. One `sed -i` command truncated `build.prop` to 0 bytes. Edit
> images offline instead.
