# Porting notes: LineageOS 24 on a 3.18 kernel

What broke when moving the universal7880 device (Exynos 7880, Linux 3.18, legacy HWC1 and gralloc0) from LineageOS 22.2 to LineageOS 24.0, in the order it showed up, and what fixed it. Written for anyone porting another legacy-kernel device.

The starting point was the universal7880 community's `lineage-22.2` trees and their `lineage-23.2` kernel work (BPF and syscall backports for Android 16 QPR2).

## Approach

The community's forked HAL repositories (`hardware/samsung`, `hardware/samsung_slsi-linaro/*`) were rebased: upstream LineageOS `lineage-24.0` first, the community commits on top. That was less work than fixing 22.2 code error by error. The device tree was fixed in place.

## Build system

| Problem | Fix |
|---|---|
| `hardware/samsung/mkbootimg.mk`, `dtbhtool` and LineageOS's `mkbootimg --dt` are gone | Reverted the `dtbhtool` deletion in `hardware/samsung`. The device's `mkbootimg.mk` builds `dt.img` itself and runs `mkbootimg_dt.py` after AOSP `mkbootimg` to add the DTBH device tree and `SEANDROIDENFORCE`. The result matches the 22.2 `boot.img` layout byte for byte |
| `TARGET_SPECIFIC_HEADER_PATH` was dropped | Restored in `build/soong` and `build/make`. The device's `hardware/gralloc.h`, `hardware/camera3.h` and `telephony/ril.h` change constants and struct layouts shared with vendor blobs, so they must come before the AOSP headers |
| LineageOS 24 forces Clang for kernels | GCC 4.9 through `KERNEL_CC` / `KERNEL_CROSS_COMPILE` in `BoardConfig.mk`. Define them with `=`, not `:=`: `BUILD_TOP` is only set later |
| Kernel host tools fail to link (`fixdep` looks for libgcc) | 3.18 ignores `HOSTLDFLAGS` for single-file host programs: `HOST_LOADLIBES="-fuse-ld=lld --rtlib=compiler-rt"` in `TARGET_KERNEL_ADDITIONAL_FLAGS` |
| Soong analysis needs more memory than the host has | `PRODUCT_SOURCE_ROOT_DIRS` excludes `cts`, `test/cts-root`, `device/google`, `device/qcom`, `hardware/qcom` (except `wlan`) and `vendor/qcom`, with `ALLOW_MISSING_DEPENDENCIES=true`; `cts/libs/json` stays in because a `frameworks/base` host tool needs it. Go GC target lowered to 40% in `build/blueprint`. Peak was still about 33 GB |
| `CtsBionicRootTestCases` (arm and arm64) install to the same path | Gone with `test/cts-root` excluded |
| Soong config keys that are now typed | `"true"` strings for bool keys fail: use `soong_config_set_bool` (hit three times: `GRALLOC_VERSION0`, health `charging_control_supports_bypass`, `libui.legacy_gralloc`) |
| Newer Clang: `|` between booleans under `-Werror` in legacy HWC1 | `||` |
| gralloc0 `gralloc_priv.h` includes `<linux/ion.h>`; upstream dropped the `libion` dependency | `libion_headers` in `header_libs` of `libExynosOMX_OSAL` |
| Vendor `file_contexts` rejects identical duplicates | Dropped the device's `/dev/sec-nfc` label, which the common Exynos policy already has |

## Packages and HALs that LineageOS 24 removed or replaced

| Was | Now |
|---|---|
| Own HIDL LiveDisplay 2.1 service | Upstream `vendor.lineage.livedisplay-service.samsung-exynos` (AIDL); its domain needs `vndbinder_use` |
| `vendor.lineage.fastcharge@1.0-service.samsung` | `vendor.lineage.health-service.default`, with the fast charge node (`/sys/devices/virtual/sec/switch/afc_disable`) and the charging control node (`batt_slate_mode`) set in `BoardConfig.mk`. Without an explicit charging path the service loops looking for Qualcomm and Pixel nodes |
| HIDL health 2.1, device `charger` service | AIDL `android.hardware.health-service.samsung` (and its recovery variant); off-mode charging is its `vendor.charger` |
| HIDL Bluetooth audio 2.0 | AIDL `android.hardware.bluetooth.audio-impl`, loaded by the audio HAL with the current AOSP `service.cpp` |
| HIDL memtrack | Dropped: the AIDL services read `/sys/kernel/gpu/mem_info`, which this Mali driver does not have |
| `vendor/lineage/config/device_framework_matrix.xml` | A product module now |
| Manifest target FCM level 5 | 7: LineageOS 24 ships framework matrices from level 7 only. `checkvintf --check-compat` on the built images is a quick rehearsal |
| `AntHalService`, `configstore` | Gone upstream |

## Installing

- **`update-binary` aborts: `arc4random data MADV_WIPEONFORK failed`.** Android 17's bionic aborts when the kernel lacks `MADV_WIPEONFORK` (Linux 4.14). It hits the static updater first and would hit every process. Fixed in bionic with OpenBSD's pid-based fork detection as the fallback.
- **`assert failed: update_dynamic_partitions`.** System plus its reserved space plus vendor exceeded the retrofit group. Reserved system space went from 2.0 GB to 1.7 GB. Add up the `resize` lines of `dynamic_partitions_op_list` against `add_group` before flashing.
- Lineage Recovery verifies the zip in one full read, asks "install anyway?", then reads it again. Don't put a timeout on `adb sideload`.

## First boots

Each line is one failure and its fix.

1. **Reboot loop, `reboot,bpfloader-failed`.** Critical BPF programs don't load on the 3.18 eBPF backport:
   - `netd.o` uses `bpf_sk_storage_get` (the backport offers it only to sock programs) and helpers 84 to 86 (`bpf_sk_lookup_tcp/udp`, `bpf_sk_release`). Stubbed in `packages/modules/Connectivity`; the cost is the per-app loopback restriction. The `SO_ANDROID_DROP_REASON` getsockopt hook must still answer, or netd's self-test aborts and `netd1shot` reboots the device.
   - `bpfRingbufProg` (test only, critical on userdebug): made non-critical in `system/bpf`.
   - Health `filterPowerSupplyEvents.o`: the verifier has no bounded loops ("back-edge"). Made non-critical in `hardware/interfaces`; healthd filters in userspace. The kernel also gained `bpf_skb_load_bytes` for socket filters.
2. **ART.** The userfaultfd GC needs a newer kernel: `PRODUCT_ENABLE_UFFD_GC := false`.
3. **Power HAL exits at once.** `libperfmgr.so` was not installed: add the Soong namespace `hardware/google/pixel/power-libperfmgr`.
4. **Frozen boot logo, composer aborts with "gralloc-mapper is missing".** `libui` needs `libui.legacy_gralloc` (a bool).
5. **Boot animation forever, `system_server` crash loop: `Invalid feature flag` in AdvancedProtectionService.** `frameworks/base` patch from the exynos7870 project.
6. **Black screen after the animation, watchdog every 70 s.** The display thread waits for `ISunlightEnhancement`; the kernel creates `/sys/class/mdnie/mdnie/lux` with mode 0000, so LiveDisplay never registers it. `chmod 0660` in the init rc.
7. **Native zygote children abort.** `zygote_next` aborts its children on legacy cgroup setup failures and on capabilities the kernel doesn't know (`CAP_PERFMON`, `CAP_BPF`, `CAP_CHECKPOINT_RESTORE`), which stops sandboxed Chrome and WebView processes and stalls app launches. Two `system/zygote` patches from the exynos7870 project, applied before it could bite here.
8. **`com.android.phone` killed in a loop.** Two causes: `vendor_init` could not create the EFS links under `/mnt` (parents still labelled `tmpfs` at early-init), so rild found no `nv_data.bin`; and LineageOS 24's `secril_config_svc` sets `ro.vendor.multisim.simslotcount`, while the device rc started the second rild on `ro.multisim.simslotcount`.
9. **Camera HAL crashes in `ion_open`.** Android 17 builds `libion` as a stub unless `libion.legacy_impl` is set.

## Debugging without adb

A bootloop before adb comes up leaves only `/proc/last_kmsg`. Recovery adb was `unauthorized`, so the log was read with a tiny sideloadable zip whose `update-binary` is a shell script that prints filtered `last_kmsg` lines through `ui_print`. Unplug USB before forcing the phone off: off-mode charging boots for a few seconds and overwrites the log.

Other things worth knowing:

- LineageOS userdebug has `ro.debuggable=0`, so adb is a plain `shell` user. Read ANRs with `dumpsys dropbox --print system_app_anr`.
- Streamed `adb install` fails with `splice failed: EINVAL` on this kernel; use `adb install --no-streaming`.
- MindTheGapps 17 ships Play Services as an EROFS (LZ4) APEX; it mounts on this kernel.
- With all of `.repo` symlinked to another disk, Soong's nsjail sandbox could not remount `.repo/manifests.git`. Symlink only `projects/` and `project-objects/`.
