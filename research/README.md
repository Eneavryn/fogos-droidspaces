# Research excerpts

Trimmed excerpts of third-party sources consulted during FogOS DroidSpaces
development — only the parts that informed this project's patches, config
fragments and decisions are kept. They are **not** part of the FogOS
customization layer. Each excerpt retains its original licensing. Full
upstream trees remain at the URLs below (and in the local development
workspace); nothing here is needed to build.

## Droidspaces-OSS — `research/Droidspaces-OSS/` (~100K)

- Upstream: https://github.com/ravindu644/Droidspaces-OSS
- Revision: `0595f961392fe755ef0da6dacc592064d41cc3a7` (DroidSpaces 7.6.0)
- License: GPL-3.0 (`LICENSE` kept alongside)
- Kept, because FogOS depends on it:
  - `Documentation/Kernel-Configuration.md` — the upstream kernel
    requirements guide audited against in `docs/`.
  - `Documentation/resources/kernel-patches/GKI/below-kernel-6.12/` — the
    upstream SYSVIPC/POSIX_MQUEUE kABI patches that `patches/` adapts
    (see those patches' headers for authorship).
  - `src/cli/check.c` — the requirements checker defining the feature probes.
- Removed in cleanup: the Android app, remaining sources/docs/images,
  `fastlane/`, `external/` (incl. the uninitialized busybox submodule),
  tests and CI — none of it bears on the kernel customization layer.

## KernelSU-Next legacy — `research/KernelSU-Next-legacy/` (~1.1M)

- Upstream: https://github.com/KernelSU-Next/KernelSU-Next
- Kept: `kernel/` subtree from branch `legacy` @
  `e5f5ec998de88b9cf43c62cff8f7ae12d3f4800a` (the line applicable to
  4.19–5.4 kernels, built-in integration) — the reference for the optional
  variant under `../kernelsu-next/` (Kconfig/Kbuild hook selection,
  `setup.sh`, `patch_memory.c`).
- License: GPL-2.0 for `kernel/` (`kernel/LICENSE` kept), matching upstream.
- Removed in cleanup: the former `research/KernelSU-Next/` snapshot of the
  `dev` branch @ `637c18ba359ea6e63bb7d32e1876853513dc447c`. The dev line
  was rejected for this 5.4 tree during evaluation; only its revision is
  recorded here. SUSFS was explicitly out of scope and is not included
  anywhere here.
- Status in this project: the legacy built-in path is maintained as a
  separate optional variant (`../kernelsu-next/`); **APatch remains the
  default root solution** (see `../docs/DECISIONS.md`).

## How research findings were used

- Requirements checker probes in `src/cli/check.c` → the feature matrix in
  `docs/ABI_COMPATIBILITY.md` and the Tier classification used for fragments.
- Upstream kABI patches → adapted in `patches/` (see their headers for authorship).
- KernelSU-Next legacy analysis → `kernelsu-next/README.md` (hook-mode
  decision, manager pairing, edge cases; not the default).
