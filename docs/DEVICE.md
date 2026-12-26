# Device notes — Moto G34 5G (fogos)

- SoC: Qualcomm SM6375 (Snapdragon 695-class, "holi" platform), arm64.
- Kernel: Linux 5.4.302, Qualcomm GKI (QGKI) — vendor drivers mostly built-in;
  60 loadable modules ship in `vendor.img:/lib/modules` (the OTA payload has
  **no separate vendor_dlkm partition** on this device).
- Boot image: header **v3**, pagesize 4096, LZ4 generic ramdisk, os 17.0.0 /
  patch 2026-12 on the validated build. The DTB is **not** in `boot.img`
  (empirically dtb_size=0) — it lives in `vendor_boot.img` (323,606 bytes),
  despite `BOARD_INCLUDE_DTB_IN_BOOTIMG=true` in the device config.
  DTBO is a separate partition; recovery runs from `boot` (recovery-as-boot).
- Partitions (96 MiB boot / 96 MiB vendor_boot / 24 MiB dtbo): only `boot`
  needs replacing for a CRC-clean kernel; `vendor_boot` ramdisk carries
  7 of the same modules (byte-identical copies) for first-stage/recovery.
- **Slot quirk (seen 2026-12-27):** after a bad/interrupted boot flash both
  slots can end up marked `slot-unbootable: yes` with an empty
  `current-slot`, and the bootloader drops to fastboot with "no bootable
  A/B slot / Failed to boot linux". Plain `fastboot flash boot <img>` then
  fails with *"Failed to identify current slot"* — flash an explicit slot
  instead and activate it (check state with `fastboot getvar
  slot-unbootable:a` / `:b`):
  `fastboot set_active a && fastboot flash boot_a <img> && fastboot reboot`
  (repeat with `b` if needed). A good stock `boot.img` in either slot
  recovers the device; recovery-as-boot means a corrupt `boot` also takes
  recovery with it, so fastboot is the only way back.
- Scheduler: Qualcomm **WALT** (`CONFIG_SCHED_WALT=y`) is load-bearing for
  the platform. `CONFIG_CFS_BANDWIDTH` depends on `!SCHED_WALT`, so CPU
  quota cgroups are unavailable on this kernel; cpuset pinning works.
- Cgroups on the host are hybrid: legacy v1 mounts plus a unified v2
  hierarchy (memory controller). DroidSpaces mounts its own cgroup2 inside
  containers, which is what makes controller availability a kernel-config
  question rather than a host-mount question.
- `CONFIG_ANDROID_PARANOID_NETWORK` does not exist in this 5.4 tree
  (removed upstream); socket capability checks are the mainline form.
