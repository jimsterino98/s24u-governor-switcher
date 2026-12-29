# S24 Ultra Governor Switcher

A KernelSU Next module with a WebUI for changing the CPU governor on the Galaxy S24 Ultra without the usual reboot.

> [!WARNING]
> This changes how your kernel and Samsung's performance service behave. It can cause reboots, extra heat or worse. Use it at your own risk.

## Tested on

One phone, over a short period so far:

| | |
|---|---|
| Device | Galaxy S24 Ultra (SM-S928B) |
| ROM | BeyondROM 6.2 (EZK1) |
| Kernel | 6.1.162-android14 "-Wild" |
| Root | KernelSU Next |

Only `schedutil` has been reported working. The other governors in the list are untested.

The module checks that your phone's `config_chipset.json` and `config_vendor.json` exactly match the ones its edits were made from. If they don't, it refuses to switch.

## Install

1. Download the zip from **Releases**.
2. Install it in KernelSU Next and reboot.
3. Open the module's WebUI, pick a governor and tap **Apply**.

Don't run another tuning module, such as Max Manager, at the same time.

## What it does

When you apply a governor other than `walt`, it:

1. Turns off Samsung's "adaptive boost" (`cpufreq_limit/ab_enabled`).
2. Mounts edited HyPer configs over `/vendor/etc/hyper`. Nothing in `/vendor` is overwritten.
3. Restarts the HyPer service.
4. Sets the governor and locks it.

Choosing **walt** or **Default** reverses this. A reboot also returns to stock.

**Apply again after reboot** is off by default. If the phone restarts within 150 seconds of applying, it is switched off again.

## Why adaptive boost is turned off

In crash logs from the test phone, the kernel panicked when Samsung's `cpufreq_limit` called a WALT function while `schedutil` was active. Both app requests and touch boost reached that call. Editing the config files alone did not stop it.

## Troubleshooting

**Save report to Download** in the WebUI collects the module's state. For a reboot, run this as soon as the phone is back up:

```
su -c 'cat /proc/last_kmsg > /sdcard/Download/crash.txt'
```

Reports and kernel logs can contain details that identify your phone. Check them before posting them publicly.

## Building

Zip the **contents** of `module/`, so that `module.prop` is at the top level of the zip.

## Credits

- TODO: add names (original script, edited HyPer configs, testing, XDA post)

The files in `module/files/` are modified Samsung configuration files.
