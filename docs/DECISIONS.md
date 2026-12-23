# Decision log

- **Sweet Spot is the canonical profile.** Extended features plus
  `CONFIG_FHANDLE=y` and `CONFIG_FW_LOADER_COMPRESS=y` are the largest set
  measured to keep all 60 stock modules loadable (0 CRC changes).
  It is compiled and CRC-audited, but not yet boot-tested on device.
- **`CONFIG_CGROUP_PIDS` excluded.** Measured: enabling it alone changes
  4,433 export CRCs and breaks all 60 stock modules (via
  `CGROUP_SUBSYS_COUNT` growth). No padding patch exists. Revisit only with
  an all-partitions (boot+vendor_boot+vendor_dlkm) deployment.
- **nftables set excluded from the Sweet Spot.** Measured: 2,717 CRC
  changes, 47/60 stock modules broken. Docker/Podman in-container should
  use the iptables-legacy backend on the Sweet Spot kernel.
- **`CONFIG_CFS_BANDWIDTH` stays off.** Kconfig requires
  `!SCHED_WALT`; disabling Qualcomm WALT is not an acceptable trade.
  CPU pinning via cpusets is the supported alternative.
- **KernelSU-Next evaluated; APatch remains the default root solution.**
  A separate experimental variant (`ksu-sweet-spot` profile, legacy
  built-in integration) is maintained in this repository for evaluation;
  the two root paths must not be combined in one image. Stock-module
  compatibility of the KernelSU variant must be measured before any
  device use, exactly like every other profile change.
- **`CONFIG_MODVERSIONS` is never disabled** and CRC checks are never
  bypassed to force-load modules.
- **Upstream is the archive.** We do not mirror LineageOS history; pins in
  `manifests/upstream-versions.yml` plus our patches/fragments are the
  complete record of the customization layer.
