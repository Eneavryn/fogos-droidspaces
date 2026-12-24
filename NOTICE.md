# Notices and attribution

- **LineageOS** (https://lineageos.org): upstream kernel and device trees are
  GPL-2.0-or-later Linux kernel sources. The patches in `patches/` are
  modifications of kernel files (`include/linux/sched.h`,
  `include/linux/sched/user.h`) and inherit those files' GPL-2.0 licensing
  and SPDX identifiers.
- **DroidSpaces** (ravindu644/Droidspaces-OSS): the upstream project whose
  kABI patch approach (`kernel-patches/GKI/below-kernel-6.12`) the two
  patches here adapt — SYSVIPC padding work by nullptr-t-oss and the
  POSIX_MQUEUE padding work by lateautumn233. Adaptation and SM6375-specific
  context fixes are by the FogOS DroidSpaces contributors.
- **APatch / KernelPatch** (bmax121): the root solution this project targets
  for deployment. No APatch code is included in this repository.
- **KernelSU-Next**: evaluated during development and kept as a separate
  optional variant under `kernelsu-next/` (integration scripts and config
  fragment only; upstream code is fetched at build time, not included).
- **Android Clang toolchain**: fetched at build time from
  android.googlesource.com (see `manifests/upstream-versions.yml`); binaries
  are not redistributed in this repository.
- Build invocation variables mirror LineageOS `vendor/lineage/build/tasks/kernel.mk`
  conventions (ARCH/CLANG_TRIPLE/CROSS_COMPILE/CC/LD), reimplemented in
  `scripts/configure.sh` and `scripts/build.sh`.
