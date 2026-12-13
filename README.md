# KernelSU-Next for the Lava Play Ultra 5G (lxx521)

Root for the Lava Play Ultra 5G (`lxx521`, MediaTek MT6878) by patching the
`init_boot` ramdisk with KernelSU-Next.

Nothing here is a prebuilt root image. This repository is documentation,
checksums and a patching script. You bring the stock `init_boot.img` from your
own phone (or from an official Lava service package), verify it against the
hash below, and patch it on your own machine. That way you never have to trust
a rooted image someone else uploaded.

## Supported builds

| Build | Android | Kernel | Slot in our test device | KernelSU-Next LKM |
| --- | --- | --- | --- | --- |
| `B_V09_261104` | 16 (SDK 36) | `6.1.145-android14-11` | `b` | **Unverified** on this kernel |
| `SW_V13` | 15 (SDK 35) | `6.1.115-android14-11` | `a` | Works (see `legacy/android-15`) |

Android 16 build details, hashes and a verification checklist are in
[`docs/android-16-b-v09-261104.md`](docs/android-16-b-v09-261104.md).

Android 15 notes stay available in
[`docs/android-15-sw-v13-legacy.md`](docs/android-15-sw-v13-legacy.md). The
original Android 15 work, findings and CI live on the `legacy/android-15`
branch.

### About the unverified LKM

KernelSU-Next ships one kernel module per KMI. The pinned module is built for
`aarch64_android14-6.1` and was tested on Android 15 with kernel `6.1.115`.
Android 16 uses kernel `6.1.145` with the same KMI, so the module is expected to
load, but nobody has run it on this build yet. Treat the first boot as an
experiment and keep the stock image one command away.

### SuSFS (optional, UNVERIFIED)

SuSFS is not built into the patched `init_boot`. KernelSU-Next v3.4.2 ships it
as a loadable kernel module, `susfs_guard_lkm.ko`, inside the pinned `ksud`
binary, and `ksud susfs load` loads it at runtime after root. An
`android14-6.1` module is embedded, which matches this device's KMI, but it is
built against the KMI headers rather than Lava's `6.1.145` source. Loading it on
this build is **UNVERIFIED**.

On the still-stock phone the support query reports "SUSFS operation not
supported" because no module is loaded yet; that is expected and proves nothing
either way. Load it with `ksud`, never with a plain `insmod`. Test it only after
root works, one step at a time, with the order and rollback documented in
[`docs/android-16-b-v09-261104.md`](docs/android-16-b-v09-261104.md).

## Read this before flashing

- **Never cross-flash.** Android 15 and Android 16 `init_boot` images are not
  interchangeable. Verify the hash before every flash.
- **Flash the active slot only.** Ask the bootloader with
  `fastboot getvar current-slot`, then flash `init_boot_<slot>`.
- **`init_boot` is not `boot` or `vendor_boot`.** Flashing the wrong partition
  will not boot.
- **Never flash** `preloader`, `lk`, `tee`, `super`, `userdata`, `nvram`,
  `nvdata`, `modem` or `persist`.
- Unlocking the bootloader wipes all user data.
- Keep the stock `init_boot` for your build. That file is your rollback.

## Requirements

- Linux, or Termux on Android, with `bash`, `curl` (or `wget`) and `sha256sum`.
- `adb` and `fastboot` from platform-tools.
- An unlocked bootloader with USB debugging enabled.
- About 8 MiB of free space for the image, plus roughly 10 MB for the pinned
  tools.

## Verify the stock image

Extract `init_boot.img` from your own build or from the official Lava service
package. Then pick the line that matches your phone exactly:

```bash
# Android 16, B_V09_261104
sha256sum init_boot.img
# 343a5fe09b0bebda4b9468da2a1402b85b5636b69f51076014e5671784d011fc

# Android 15, SW_V13
sha256sum init_boot.img
# 02a681928e86ff82b37b247715b45f81c5b1d4213bbb5d5bd071303cedab2d0e
```

If the hash does not match, stop. Do not patch and do not flash.

The full list of known-good hashes is in [`SHA256SUMS`](SHA256SUMS).

## Patch locally

```bash
./scripts/patch-init-boot.sh --build a16 --stock /path/to/init_boot.img --out ./out
```

What the script does:

1. Checks the stock image hash against the build you selected, and refuses the
   other build's image instead of letting you cross-flash.
2. Downloads the pinned KernelSU-Next `v3.4.2` patcher and LKM, and verifies
   both SHA-256 hashes before running anything.
3. Runs the official `ksud boot-patch`, which installs `ksuinit` as `/init`,
   keeps the real init as `/init.real`, and embeds `kernelsu.ko`.
4. Checks the output starts with the `ANDROID!` magic and prints its SHA-256.

Options:

| Flag | Meaning |
| --- | --- |
| `--build a16\|a15` | Selects the expected stock hash. Default `a16`. |
| `--stock PATH` | Stock `init_boot.img`. Default `./init_boot.img`. |
| `--out DIR` | Output directory. Default `./out`. |
| `--kmi KMI` | Kernel module interface. Default `android14-6.1`. |
| `--ksud PATH` | Use an already downloaded, hash-pinned `ksud` binary. |
| `--lkm PATH` | Use an already downloaded, hash-pinned `kernelsu.ko`. |
| `--with-manager` | Also download the matching manager APK. |

Pass `--help` for the full list.

## Flash

```bash
adb reboot bootloader
fastboot getvar current-slot          # expect b on this Android 16 build
fastboot flash init_boot_b out/init_boot_patched_a16_261104.img
fastboot reboot
```

Use `init_boot_a` instead if `current-slot` reports `a`.

Then install the manager APK from the same KernelSU-Next release, open it once
so it extracts `/data/adb/ksud`, and reboot.

## Verify root

```bash
adb shell su -c id
# uid=0(root) gid=0(root)
adb shell ls /data/adb/modules
adb shell uname -r
```

In the manager app you should see the KernelSU-Next version, an active
kernel/root status and the module list. If `su` is missing, or the phone does
not boot, roll back.

## Rollback

```bash
adb reboot bootloader
fastboot flash init_boot_b /path/to/init_boot_stock_261104.img
fastboot reboot
```

That is the whole recovery path. A bad `init_boot` does not require reflashing
the full firmware package.

## Repository layout

```
docs/        build notes and verification checklists
scripts/     patch-init-boot.sh
SHA256SUMS   known-good stock images and the Android 16 package
```

Firmware, stock images and patched images are not tracked here. `.gitignore`
blocks `*.img`, `*.zip`, `*.bin`, `*.apk` and `*.ko` so they cannot be committed
by accident.

## Credits

KernelSU-Next by the KernelSU-Next team, and the lxx521 device tree work by
fahimfrk. Stock firmware comes from Lava and is not redistributed here.
