# 03 — Observability: how to get information off this device

**The device boots now, so `adb root` is the primary tool.** The offline marker technique below is
what got us there when there was no adb, no console and no USB — keep it for any future boot that
hangs before `on boot`.

---

## PRIMARY: adb with root (works whenever the device boots)

The GSI is **userdebug**, and `boot_goodkeys.img` carries adb_keys, so the device authorises
automatically — `adb devices` shows `device`, not `unauthorized`.

```bash
ADB=$(nix shell nixpkgs#android-tools --command sh -c 'command -v adb')
"$ADB" root          # restarts adbd as root; uid=0(root) context=u:r:su:s0
```

`adb root` is lost whenever the framework restarts — re-run it if commands start failing with
`Must be root`.

### The three commands that found the root cause

**1. Java stack of a hung system_server** — names the exact blocked call:

```bash
PID=$(adb shell pgrep -f system_server | head -1)
adb shell "rm -f /data/anr/*; kill -3 $PID; sleep 6"
adb shell 'sed -n "/\"main\"/,/^$/p" $(ls -t /data/anr/* | head -1)'
```

**2. Native backtrace of a hung native process** — `debuggerd`:

```bash
adb shell debuggerd -b <pid>          # backtrace only
adb shell debuggerd -bj <pid>         # plus java traces
```

Read *all* threads, not just the first. In the vold case every binder thread sat in
`NonPI::MutexLockWithTimeout` while the main thread held the lock inside
`getServiceInternal<IBootControl>()` — the pile-up is the signal.

**3. Thread states without a full dump** — cheap triage:

```bash
adb shell 'for t in /proc/<pid>/task/*; do
  printf "%s %s %s\n" "$(basename $t)" "$(cat $t/comm)" "$(cat $t/wchan)"; done'
```

`binder_ioctl_write_read` = waiting on a binder/HIDL call. `futex_wait_queue_me` = waiting on a
lock. `poll_schedule_timeout` = idle poll loop.

### SELinux denials are the fastest root-cause signal

```bash
adb logcat -d -b all | grep 'avc: denied'
adb shell 'ls -RZ /vendor | grep -i unlabeled'     # audit for missing labels
adb shell ls -Z /vendor/etc/                       # compare siblings
```

`tcontext=u:object_r:unlabeled:s0` means a file has **no** `security.selinux` xattr — almost always
a `debugfs write` that did not restore it. See [01-access.md](01-access.md).

### Other useful probes

```bash
adb logcat -d -b crash                       # aborts + tombstone backtraces
adb shell lshal | grep <hal>                 # is a HAL registered? which clients?
adb shell dumpsys input  | grep Viewport     # display/input rotation
adb shell dumpsys window | grep mCurrentFocus
adb shell getprop | grep init.svc.           # every service's state
adb exec-out screencap -p > shot.png         # works as-is on LineageOS 20
```

On the retired phh Android 12 GSI, `screencap` returned 0 bytes and killed SurfaceFlinger under the
default `skiagl` backend, and needed `debug.renderengine.backend=gles`. That was a property of that
build — see [04-findings.md](04-findings.md) §6. It does not happen on LineageOS 20.

---


## FALLBACK: the marker technique (for boots that never reach `on boot`)

`/metadata` (`md_udc`) is first-stage-mounted and can be read back offline with mtkclient. init's
`write` command creates files. So init can drop a breadcrumb per boot stage, and you read them
afterwards. **No USB, no console, no adb needed.**

Put this at `/etc/init/zzz-marker.rc` in the **vendor** image (a 602 MB write, not the GSI's 2.4 GB):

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

Add per-service probes as needed:

```
on property:init.svc.<name>=running
    write /metadata/MARK_X_<name>_running 1
on property:init.svc.<name>=stopped
    write /metadata/MARK_Y_<name>_stopped 1
```

Read back:

```bash
mtk ro 0x7688000 0x169a000 work/md_udc_X.bin
debugfs -R "ls -p /" work/md_udc_X.bin | tr "/" "\n" | grep MARK_
```

**File attributes that work:** mode 0644, uid/gid 0,
`security.selinux = u:object_r:vendor_configs_file:s0` (34 B **with trailing NUL** — use
`ea_set -f work/vlabel.bin`, copied from an existing vendor rc).

### Two caveats that will mislead you

1. **A blocked init cannot run queued property-trigger actions either.** An absent `init.svc.*`
   marker does **not** prove the service never started — init may simply have been parked before it
   could process the trigger. Only stage markers are unambiguous.
2. **Service names must be exact.** `MARK_D` never fired for a whole session because the service was
   guessed as `vendor.keymaster-4-1`; the real name is `vendor.keymaster-4-1-trustkernel`. Grep the
   vendor rc files for the real name before writing a probe.

### Ordering guarantee

Our `zzz-marker.rc` parses **last**, so if `MARK_N` is present, every other rc file's block for that
stage has already completed. That is how session 12 proved vendor's `on post-fs` USB gadget setup ran.

## The BCB channel — `para`

The bootloader control block in `para` carries a reason string that userspace writes and you can
read offline. This is how `--reason=init_user0_failed` was recovered, which proved the boot reached
`post-fs-data` and refuted two sessions of deductions.

```bash
mtk ro 0x108000 0x80000 work/para_X.bin
strings work/para_X.bin | head
```

## expdb — real but severely rate-limited

A ~3.0 MB ring starting at byte **17,842,178**. Each boot appends ~70 KB; a kernel console is
0.6-1.5 MB.

- **A hanging boot's console is NEVER saved to expdb.** Only a boot that ends in a self-reboot or
  abnormal reset gets flushed. Force-power-off produces nothing. This invalidated a lot of earlier
  effort — do not plan around reading a hang's console.
- The kernel console lives in the DRAM log store until the next preloader+LK pass copies it into
  expdb, and **BROM/DA retrains DRAM**. So after an interesting boot, do not enter BROM first.
- Reads do not disturb it (`fresh6` and `fresh7` are byte-identical). It went stale from *repeated
  power cycles evicting records*, not from reading.
- Budget: **one boot, one read.**
- Re-reading expdb without a boot in between cannot show anything new.

## What does not work — do not rebuild these

| Approach | Why it is dead |
|---|---|
| ramoops / pstore | No ramoops DTB node. The expdb pstore slot is uninitialised noise (17466 printable bytes of 917504, zero 8-char runs). |
| ramoops via DRAM memread | Any preloader session retrains DRAM; the buffer reads back as garbage. |
| adb in recovery | adbd `Could not set SELinux context for subprocess` → SIGABRT. adbd is not in the six domains granted `process:setcurrent`. The SYNC service still works (`adb ls`, `adb pull`). |
| Early-adb rc instrumentation | Tried v1, v2 (`vendor.usb.acm_cnt=0` fix), v3 (self-contained, `on early-fs`). All silent. We now know why: init parks before reaching any of them. |
| SELinux permissive | Cannot be enabled at all here — see [05-eliminated.md](05-eliminated.md). |
