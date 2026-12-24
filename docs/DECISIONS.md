# Decision log

- **Standard is the canonical (default) profile**, paired with APatch root.
  Extended features plus `CONFIG_FHANDLE=y` and
  `CONFIG_FW_LOADER_COMPRESS=y` are the largest set measured to keep all 60
  stock modules loadable (0 CRC changes). It is compiled and CRC-audited,
  but not yet boot-tested on device.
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
- **Root solution locked: Standard + APatch is the default.**
  KernelSU-Next is kept as a separate optional variant under
  `kernelsu-next/` (own config, scripts, Docker, docs), never combined
  with APatch in one image. Why not default — the author's honest reasons:
  (1) this phone has no spoofing/hiding requirement (no app needs root or
  module mounts hidden), so KernelSU's concealment features buy nothing
  here; (2) APatch is judged likely to remain long-maintained and is
  easily supported for this kernel, since KernelPatch patches the boot
  image instead of being compiled into the source. For the variant's
  kprobe-over-syscall-table hook decision and manager pairing rules, see
  `kernelsu-next/README.md`.
- **`CONFIG_MODVERSIONS` is never disabled** and CRC checks are never
  bypassed to force-load modules.
- **Upstream is the archive.** We do not mirror LineageOS history; pins in
  `manifests/upstream-versions.yml` plus our patches/fragments are the
  complete record of the customization layer.
