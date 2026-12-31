# LineageOS 24 (Android 17) for Galaxy A5 / A7 2017

An unofficial, experimental port of LineageOS 24.0 to the Samsung Galaxy A5 2017 and A7 2017 (Exynos 7880, `universal7880`), running on the device's Linux 3.18 kernel.

It is built on the [universal7880](https://github.com/universal7880) community project by **filiprrs** (Option58 on XDA), whose LineageOS 22.2 device tree, kernel and HALs are the base for everything here. This repository adds what Android 17 needed on top of that work. If you want a stable daily driver, use [their LineageOS 22.2 release](https://github.com/universal7880/lineage_release); this port is newer and far less tested.

This repository holds:

- the release builds ([Releases](../../releases)),
- the local manifest ([`local_manifests/universal7880.xml`](local_manifests/universal7880.xml)),
- the patches to LineageOS platform repositories ([`patches/`](patches)),
- notes on what broke on a 3.18 kernel and how it was fixed ([`docs/PORTING-NOTES.md`](docs/PORTING-NOTES.md)).

Discussion and test reports: [XDA thread](https://xdaforums.com/t/rom-unofficial-17-alpha-lineageos-24-0-for-a5-7-2017.4811461/).

## Status

Alpha. Tested on one phone, an SM-A520F (A5 2017) with the A520FXXSGCTL1 bootloader, without a SIM card. The A7 2017 shares the build target; one person has installed the 2026-12-04 build on an SM-A720F, but how well it runs there is not known yet.

| | |
|---|---|
| **Works** (checked on the A5) | Boot to the setup wizard in about a minute, display and GPU, touch, Wi-Fi, Bluetooth, both cameras, all 16 sensors, battery and charging, fingerprint service, both radio daemons (baseband detected, SIM slots reported) |
| **Add-ons that work** | MindTheGapps 17 (arm64), Magisk 31.1 |
| **Not tested yet** | Calls, SMS, mobile data, VoLTE (no SIM in the test phone); GPS; NFC; FM radio; hardware video decoding and encoding; audio in detail; file-based encryption; Widevine; fast-charge and charging-control toggles; any A7 2017 |
| **Known problems** | Microphone level is too low. Wakelock time for NFC and Bluetooth looked high with the screen on and USB attached (not yet checked on battery). `adb install` needs `--no-streaming` |

What differs from a normal LineageOS 24 build, because of the old kernel:

- The per-app loopback restriction in the network BPF programs is off (the kernel lacks the helpers it needs).
- ART's userfaultfd garbage collector is off (needs a newer kernel); the older collector is used.
- Memtrack is not provided (the GPU driver has no accounting node).
- ANT+ is not included (LineageOS 24 dropped the app).
- The build is signed with the public AOSP test keys. Do not treat it as a secure build.

Please report what works and what doesn't in the [XDA thread](https://xdaforums.com/t/rom-unofficial-17-alpha-lineageos-24-0-for-a5-7-2017.4811461/) or in [Issues](../../issues), with the model, the build date and a log (`adb logcat -b all -d > logcat.txt`).

## Install

**This wipes the phone. Back up first.** You do this at your own risk; a wrong step can leave the phone unable to boot until you reflash it.

You need the same setup as the community LineageOS 22.2 release: Samsung Oreo firmware and bootloader, and the **Lineage Recovery from the universal7880 22.2 release**. This port does not ship its own recovery and does not replace yours.

**Coming from stock, or if LineageOS 22.2 was never installed on the phone:** use the 2026-12-31 build (alpha 2) or newer. It should install directly, but nobody has confirmed that on a stock phone yet. The 2026-12-04 build cannot; it needs LineageOS 22.2 sideloaded first (step 5).

1. Download `recovery.img` from the [universal7880 22.2 release](https://github.com/universal7880/lineage_release/releases/tag/22.2-20261126) and install it with Odin, Heimdall or your current custom recovery, as described in [their XDA thread](https://xdaforums.com/t/rom-unofficial-15-lineageos-22-2-and-treble-for-a5-7-2017.4810405/).
2. Download the ROM zip from [Releases](../../releases) and check it against `SHA256SUMS`.
3. Boot into Lineage Recovery (`adb reboot recovery`, or hold Volume Up + Home + Power while turning the phone on).
4. Select **Factory reset → Format data / factory reset**.
5. Skip this step unless LineageOS 22.2 was never installed on the phone **and** you are installing the 2026-12-04 build, or step 6 stopped with `assert failed: update_dynamic_partitions`. Download `lineage-22.2-XXXXXXXX-UNOFFICIAL-universal7880.zip` from the [universal7880 22.2 release](https://github.com/universal7880/lineage_release/releases/tag/22.2-20261126), select **Apply update → Apply from ADB** and sideload it. Then go straight on to step 6 without rebooting into 22.2.

   The 22.2 zip creates the dynamic partition metadata on `SYSTEM`. The 2026-12-04 build of LineageOS 24 lacks the file for that and stops with `Logical partition metadata has invalid geometry magic signature`; newer builds include it.
6. Select **Apply update → Apply from ADB** and run:
   ```
   adb sideload lineage-24.0-XXXXXXXX-UNOFFICIAL-universal7880.zip
   ```
   The recovery reads the file once to verify it (adb stops near 47%), then says the signature verification failed and asks whether to install anyway. Choose **Yes** while `adb sideload` is still running on the computer, then wait for the second pass.
7. Optional: Google apps. Sideload [MindTheGapps](https://github.com/MindTheGapps/17.0.0-arm64/releases) 17.0.0 arm64 now, before the first boot.
8. Optional: root. Sideload the Magisk APK (v31.1 was tested) from recovery in the same way.
9. Select **Reboot system now**. The first boot takes a few minutes.

Updating: sideload the new zip without formatting data. Google apps survive an update; Magisk does not, so sideload it again in the same recovery session.

Going back: sideload the LineageOS 22.2 zip from the same recovery and format data.

## Build

The port was built on Ubuntu 24.04 with the usual [LineageOS build dependencies](https://wiki.lineageos.org/devices/). The tree needs about 150 GB and the output about 100 GB more.

```
mkdir los24 && cd los24
repo init -u https://github.com/LineageOS/android.git -b lineage-24.0 --git-lfs --depth=1
git clone https://github.com/hammedrz/universal7880-lineage-24 ../universal7880-lineage-24
mkdir -p .repo/local_manifests
cp ../universal7880-lineage-24/local_manifests/universal7880.xml .repo/local_manifests/
repo sync -c -j8 --no-tags --no-clone-bundle
../universal7880-lineage-24/patches/apply-patches.sh "$PWD"

source build/envsetup.sh
lunch lineage_universal7880-cp2a-userdebug
export ALLOW_MISSING_DEPENDENCIES=true
m -j6 bacon
```

Notes:

- `ALLOW_MISSING_DEPENDENCIES=true` is required. To save memory during the build analysis, the device tree leaves unused source trees (CTS, Qualcomm and Google device code) out of `PRODUCT_SOURCE_ROOT_DIRS`, and test modules elsewhere still refer to them.
- Use `lunch` with the release name (`cp2a`; see `vendor/lineage/vars/aosp_target_release`).
- The kernel is built with GCC 4.9, which the manifest adds; the device tree selects it.
- Memory: the Soong analysis peaked at about 33 GB on the 14 GB build host, so it needed a large swap (zram plus a swap file). With 32 GB of RAM or more you can drop the `patches/build/blueprint` patch, which only trades CPU time for a lower peak.
- The patches were made against LineageOS `lineage-24.0` as synced on 2026-11-30. If one no longer applies, rebase it or sync the affected project to that date.

## Sources

Ported repositories (branch `lineage-24.0`):

| Path | Repository | Contents |
|---|---|---|
| `device/samsung/universal7880` | [android_device_samsung_universal7880](https://github.com/hammedrz/android_device_samsung_universal7880) | universal7880 `lineage-22.2` + the port |
| `kernel/samsung/universal78X0-3.18` | [android_kernel_samsung_universal78X0-3.18](https://github.com/hammedrz/android_kernel_samsung_universal78X0-3.18) | universal7880 `lineage-23.2` (as of 2026-11-29) + 2 commits |
| `hardware/samsung` | [android_hardware_samsung](https://github.com/hammedrz/android_hardware_samsung) | LineageOS `lineage-24.0` + the 18 universal7880 commits + dtbhtool restored |
| `hardware/samsung_slsi-linaro/config` | [android_hardware_samsung_slsi-linaro_config](https://github.com/hammedrz/android_hardware_samsung_slsi-linaro_config) | LineageOS `lineage-24.0` + the universal7880 commits |
| `hardware/samsung_slsi-linaro/exynos` | [android_hardware_samsung_slsi-linaro_exynos](https://github.com/hammedrz/android_hardware_samsung_slsi-linaro_exynos) | same |
| `hardware/samsung_slsi-linaro/graphics` | [android_hardware_samsung_slsi-linaro_graphics](https://github.com/hammedrz/android_hardware_samsung_slsi-linaro_graphics) | same + 1 fix |
| `hardware/samsung_slsi-linaro/openmax` | [android_hardware_samsung_slsi-linaro_openmax](https://github.com/hammedrz/android_hardware_samsung_slsi-linaro_openmax) | same + 2 fixes |

Platform patches in [`patches/`](patches):

| Project | Patch | Why |
|---|---|---|
| `bionic` | arc4random: pid-based fork detection without `MADV_WIPEONFORK` | Kernels older than 4.14 reject the flag, and every process aborted |
| `build/soong`, `build/make` | Restore `TARGET_SPECIFIC_HEADER_PATH` | The device's Samsung `gralloc.h`, `camera3.h` and `ril.h` must override the AOSP headers |
| `build/blueprint` | Lower Go GC target during analysis | Only for build hosts with little RAM |
| `frameworks/base` | Don't crash `system_server` on an unresolvable AdvancedProtection flag | From the exynos7870 project |
| `system/zygote` | Tolerate legacy cgroup failures and unknown capabilities | From the exynos7870 project |
| `packages/modules/Connectivity` | netd BPF: no `bpf_sk_storage_get`, no socket lookup helpers | The 3.18 eBPF backport lacks them; a failed load reboots the phone |
| `system/bpf` | `bpfRingbufProg` is not critical | Test program the kernel cannot load |
| `hardware/interfaces` | Health `filterPowerSupplyEvents` is not critical | The 3.18 verifier rejects its loop; healthd falls back to userspace filtering |

## Credits

- **filiprrs** (Option58) and the [universal7880](https://github.com/universal7880) community: the LineageOS 22.2 device tree, the rebased and heavily backported 3.18 kernel, the HALs and the SELinux policy this port stands on. See the credits in [their XDA thread](https://xdaforums.com/t/rom-unofficial-15-lineageos-22-2-and-treble-for-a5-7-2017.4810405/) for the many people behind that work.
- **Dominggoes Isakh** and the [samsungexynos7870](https://github.com/samsungexynos7870) project: the `frameworks/base` and `system/zygote` patches, taken from their LineageOS 24 patch set, and their kernel as a reference.
- **phh** for the IMS implementation, **K9100ii** and **TALU** for commits carried in the Exynos repositories.
- The **LineageOS** team and the Android Open Source Project.

The port was done with Claude Code; the commits say where.

## License

The scripts and documents in this repository are under the [Apache License 2.0](LICENSE). Each patch carries the license of the project it applies to. The kernel is GPL-2.0; its source is linked above.
