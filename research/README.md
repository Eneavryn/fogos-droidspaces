# Research excerpts

Trimmed excerpts of third-party sources consulted during FogOS DroidSpaces
development — only the parts that informed this project's patches, config
fragments and decisions are kept. They are **not** part of the FogOS
customization layer. Each excerpt retains its original licensing. Full
upstream trees remain at the URLs below; nothing here is needed to build.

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

## How research findings were used

- Requirements checker probes in `src/cli/check.c` → the feature matrix in
  `docs/ABI_COMPATIBILITY.md` and the Tier classification used for fragments.
- Upstream kABI patches → adapted in `patches/` (see their headers for authorship).
