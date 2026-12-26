# Decision log

- **Standard is the canonical (default) profile.**
  Extended features plus `CONFIG_FHANDLE=y` and
  `CONFIG_FW_LOADER_COMPRESS=y` are the largest set measured to keep all 60
  stock modules loadable (0 CRC changes). It is compiled and CRC-audited,
  but not yet boot-tested on device.
- **Systemd 260+ guest support via CRC-neutral backports.** `patches/0003`–`0005`
  backport the 5.8 VFS additions systemd 260 made mandatory (statx mount-id/
  mount-root, `utimensat` AT_EMPTY_PATH, `faccessat2`) from the DroidSpaces
  5.4 series, adapted to leave `struct kstat`, `struct statx` and
  `syscalls.h` untouched — the plain mainline forms changed 8,502 export
  CRCs and would have broken all 60 stock modules; the adapted forms change
  **0** (verified against the pre-patch Standard build). `close_range` was
  already present in this tree, so series patches 5–7 are skipped.
- **`CONFIG_CGROUP_PIDS` excluded.** Measured: enabling it alone changes
  4,433 export CRCs and breaks all 60 stock modules (via
  `CGROUP_SUBSYS_COUNT` growth). No padding patch exists. Revisit only with
  an all-partitions (boot+vendor_boot+vendor_dlkm) deployment.
- **nftables set excluded from Standard.** Measured: 2,717 CRC changes,
  47/60 stock modules broken. Docker/Podman in-container should use the
  iptables-legacy backend on the Standard kernel.
- **`CONFIG_CFS_BANDWIDTH` stays off.** Kconfig requires
  `!SCHED_WALT`; disabling Qualcomm WALT is not an acceptable trade.
  CPU pinning via cpusets is the supported alternative.
- **Root solution deferred for now.** Builds produce the repacked Standard
  kernel image only; no root patching is bundled in this repository's build
  path at this time. An earlier alternative-root variant was evaluated and
  removed rather than maintained as dead weight. The root decision can be
  revisited later on its own merits.
- **`CONFIG_MODVERSIONS` is never disabled** and CRC checks are never
  bypassed to force-load modules.
- **Upstream is the archive.** We do not mirror LineageOS history; pins in
  `manifests/upstream-versions.yml` plus our patches/fragments are the
  complete record of the customization layer.
