# 03 — Observability: how to get information off this device

**The device boots now, so `adb root` is the primary tool.** When there was no adb, no console and
no USB, the offline marker technique below produced the root cause. Keep it for any future boot that
hangs before `on boot`.

---

## PRIMARY: adb with root

This method works whenever the device boots.

The GSI is a userdebug build, and `boot_goodkeys.img` carries adb_keys, so the device authorizes the
host automatically. `adb devices` shows `device`, not `unauthorized`.

```bash
ADB=$(nix shell nixpkgs#android-tools --command sh -c 'command -v adb')
"$ADB" root          # restarts adbd as root: uid=0(root) context=u:r:su:s0
```

The device loses root adb whenever the framework restarts. If commands start to fail with
`Must be root`, run `adb root` again.

> **Note:** LineageOS gates root adb behind a Developer Options toggle, and that setting lives in
> `/data`. If the UI does not boot, root adb is unreachable and prints
> `ADB Root access is disabled by system setting`.

### The three commands that found the root cause

**1. The Java stack of a hung system_server.** This names the exact blocked call:

```bash
PID=$(adb shell pgrep -f system_server | head -1)
adb shell "rm -f /data/anr/*; kill -3 $PID; sleep 6"
adb shell 'sed -n "/\"main\"/,/^$/p" $(ls -t /data/anr/* | head -1)'
```

**2. The native backtrace of a hung native process.** Use `debuggerd`:

```bash
adb shell debuggerd -b <pid>          # backtrace only
adb shell debuggerd -bj <pid>         # backtrace plus java traces
```

Read all threads, not only the first one. In the vold case, every binder thread sat in
`NonPI::MutexLockWithTimeout` while the main thread held the lock inside
`getServiceInternal<IBootControl>()`. The pile-up is the signal.

**3. Thread states without a full dump.** This is cheap triage:

```bash
adb shell 'for t in /proc/<pid>/task/*; do
  printf "%s %s %s\n" "$(basename $t)" "$(cat $t/comm)" "$(cat $t/wchan)"; done'
```

The value `binder_ioctl_write_read` means the thread waits on a binder or HIDL call.
`futex_wait_queue_me` means it waits on a lock. `poll_schedule_timeout` means an idle poll loop.

### SELinux denials are the fastest root-cause signal

```bash
adb logcat -d -b all | grep 'avc: denied'
adb shell 'ls -RZ /vendor | grep -i unlabeled'     # audit for missing labels
adb shell ls -Z /vendor/etc/                       # compare sibling files
```

The string `tcontext=u:object_r:unlabeled:s0` means that a file has no `security.selinux` xattr.
The cause is almost always a `debugfs write` that did not restore the label. See
[01-access.md](01-access.md).

### Other useful probes

```bash
adb logcat -d -b crash                       # aborts and tombstone backtraces
adb shell lshal | grep <hal>                 # is a HAL registered, and which clients use it?
adb shell dumpsys input  | grep Viewport     # display and input rotation
adb shell dumpsys window | grep mCurrentFocus
adb shell getprop | grep init.svc.           # the state of every service
adb exec-out screencap -p > shot.png         # works as-is on LineageOS 20
```

> **CAUTION: Run `adb root` before you read `lshal`.** Without root, `lshal` prints `N/A` in the
> server and client columns for **every** entry, which reads as "no HAL is registered anywhere".
> With root, the same command prints a real server pid. This trap produced a wrong conclusion in
> this project.

> **Note:** A service in state `running` is not the same as a service that registered with
> hwservicemanager. Use `lshal` to verify registration, and `getprop init.svc.*` only to verify
> that the process started. On this device all 189 binderized HALs have a live server.

On the retired phh Android 12 GSI, `screencap` returned 0 bytes and killed SurfaceFlinger under the
default `skiagl` backend, and it needed `debug.renderengine.backend=gles`. That behavior belonged
to that build. See [04-findings.md](04-findings.md) §6. It does not happen on LineageOS 20.

---

## FALLBACK: the marker technique

Use this method for a boot that never reaches `on boot`.

The partition `/metadata` (`md_udc`) is mounted in the first stage, and mtkclient can read it back
offline. The `write` command of init creates files. Therefore init can drop one breadcrumb per boot
stage, and you read the breadcrumbs afterwards. **This needs no USB, no console and no adb.**

Put this file at `/etc/init/zzz-marker.rc` in the **vendor** image. That is a 602 MB write, not the
2.4 GB write of the GSI:

```
on init
    write /metadata/MARK_1_init 1
on early-fs
    write /metadata/MARK_2_earlyfs 1
on fs
    write /metadata/MARK_3_fs 1
on post-fs
    write /metadata/MARK_4_postfs 1
on late-fs
    write /metadata/MARK_5_latefs 1
on post-fs-data
    write /metadata/MARK_6_postfsdata 1
on boot
    write /metadata/MARK_7_boot 1
```

You can also add per-service probes:

```
on property:init.svc.<name>=running
    write /metadata/MARK_X_<name>_running 1
on property:init.svc.<name>=stopped
    write /metadata/MARK_Y_<name>_stopped 1
```

Read the markers back:

```bash
mtk ro 0x7688000 0x169a000 work/md_udc_X.bin
debugfs -R "ls -p /" work/md_udc_X.bin | tr "/" "\n" | grep MARK_
```

These file attributes work: mode 0644, uid 0, gid 0, and
`security.selinux = u:object_r:vendor_configs_file:s0`. The label is 34 B including the trailing
NUL, so use `ea_set -f work/vlabel.bin` and copy it from an existing vendor rc file.

### Two traps

1. **A blocked init cannot run queued property-trigger actions.** An absent `init.svc.*` marker
   does not prove that the service never started. Init can park before it processes the trigger.
   Only the stage markers are unambiguous.
2. **Service names must be exact.** `MARK_D` never fired for a whole session, because the service
   name was guessed as `vendor.keymaster-4-1`. The real name is
   `vendor.keymaster-4-1-trustkernel`. Grep the vendor rc files for the real name before you write
   a probe.

### Ordering guarantee

The file `zzz-marker.rc` parses last. Therefore, if `MARK_N` is present, the block for that stage in every other rc
file already completed. Session 12 used this fact to prove that the `on post-fs`
USB gadget setup of the vendor ran.

## The BCB channel — `para`

The bootloader control block in `para` carries a reason string. Userspace writes it, and you can
read it offline. This method recovered `--reason=init_user0_failed`, which proved that the boot
reached `post-fs-data` and refuted two sessions of deductions.

```bash
mtk ro 0x108000 0x80000 work/para_X.bin
strings work/para_X.bin | head
```

## expdb — real, but severely rate-limited

The `expdb` partition holds a ring of about 3.0 MB that starts at byte 17842178. Each boot appends
about 70 KB, and a kernel console is 0.6-1.5 MB.

- **A hanging boot never writes its console to expdb.** Only a boot that ends in a self-reboot or
  an abnormal reset gets flushed. A forced power-off produces nothing. This fact invalidated a lot
  of earlier work. Do not plan around reading the console of a hang.
- The kernel console stays in the DRAM log store until the next preloader and LK pass copies it
  into expdb. **BROM and DA retrain DRAM.** Therefore, after an interesting boot, do not enter BROM
  first.
- Reads do not disturb the ring. The files `fresh6` and `fresh7` are byte-identical. The ring went
  stale because repeated power cycles evicted records, not because of the reads.
- The budget is one boot, one read. A second read with no boot between the two shows nothing new.

## What does not work — do not build these again

| Approach | Why it is dead |
|---|---|
| ramoops and pstore | There is no ramoops DTB node. The expdb pstore slot is uninitialized noise: 17466 printable bytes out of 917504, and zero 8-character runs. |
| ramoops through a DRAM memread | Any preloader session retrains DRAM, so the buffer reads back as garbage. |
| adb in recovery | adbd prints `Could not set SELinux context for subprocess` and then aborts. adbd is not in the six domains that have `process:setcurrent`. The SYNC service still works, so `adb ls` and `adb pull` function. |
| Early-adb rc instrumentation | Version 1, version 2 (the `vendor.usb.acm_cnt=0` fix) and version 3 (self-contained, `on early-fs`) were all silent. The reason is now known: init parks before it reaches any of them. |
| SELinux permissive | It cannot be enabled here at all. See [05-eliminated.md](05-eliminated.md). |
