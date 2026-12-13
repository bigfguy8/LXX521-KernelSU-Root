# Android 15 - SW_V13 (legacy)

Older notes for the Android 15 build of the Lava Play Ultra 5G. The full
history, findings and CI workflows are preserved on the `legacy/android-15`
branch; this page is just the short version.

## Build identity

| Property | Value |
| --- | --- |
| Android | 15, SDK 35 |
| Build ID | `AP3A.240905.015.A2` |
| Kernel | `6.1.115-android14-11-g6b18f0b574ab-ab12901745` |
| KMI | `android14-6.1` |
| Active slot at capture | `a` |
| KernelSU-Next | `v3.4.2`, LKM loaded, modules working |

## Images

| Image | SHA-256 |
| --- | --- |
| CI base `init_boot_stock.img` | `02a681928e86ff82b37b247715b45f81c5b1d4213bbb5d5bd071303cedab2d0e` |
| On-device stock `init_boot_a` (example device) | `51ff3ad4...` |

The two are not the same file. The CI base image was used to build and test
patches; the rollback image for a specific phone is always that phone's own
partition dump.

## Patching and flashing

```bash
./scripts/patch-init-boot.sh --build a15 --stock init_boot_stock.img --out ./out
fastboot flash init_boot_a out/init_boot_patched_a15_sw_v13.img
```

Use `init_boot_b` if the active slot is `b`. Never flash an Android 16
`init_boot` onto an Android 15 device, or the reverse.

## Why it is legacy

Android 16 moved to kernel `6.1.145` and slot `b` on the test device. The
Android 15 image layout, hashes and any slot assumptions do not carry over, so
the two builds are kept apart on purpose.
