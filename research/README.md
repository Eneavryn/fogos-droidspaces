# Research snapshots

Third-party source snapshots collected during FogOS DroidSpaces development.
They are kept here for reference and provenance; they are **not** part of the
FogOS customization layer and must not be confused with it. Each snapshot
retains its original licensing (see below). Working copies in the development
workspace are the originals; these are verified copies at the exact revisions
investigated.

## Droidspaces-OSS — `research/Droidspaces-OSS/`

- Upstream: https://github.com/ravindu644/Droidspaces-OSS
- Revision: `0595f961392fe755ef0da6dacc592064d41cc3a7` (DroidSpaces 7.6.0)
- License: GPL-3.0 (`LICENSE` in the snapshot; backend sources GPL-3.0-or-later)
- Why it matters: the container runtime this kernel targets. Its checker
  (`src/cli/check.c`), configuration guide (`Documentation/Kernel-Configuration.md`)
  and feature docs define every kernel requirement audited in `docs/`.
  The SYSVIPC/POSIX_MQUEUE kABI patch approach adapted in `patches/` also
  originates from this repository's `Documentation/resources/kernel-patches/`.
- Note: `external/busybox/` is an uninitialized submodule in the snapshot
  (empty), matching how it was investigated.

## KernelSU-Next — `research/KernelSU-Next/` and `research/KernelSU-Next-legacy/`

- Upstream: https://github.com/KernelSU-Next/KernelSU-Next
- `research/KernelSU-Next/`: sparse snapshot of branch `dev`
  @ `637c18ba359ea6e63bb7d32e1876853513dc447c`
  (`kernel/`, `docs/`, `website/` directories as investigated).
- `research/KernelSU-Next-legacy/`: `kernel/` subtree archived from branch
  `legacy` @ `e5f5ec998de88b9cf43c62cff8f7ae12d3f4800a` (fetched and inspected;
  the applicable line for 4.19–5.4 kernels, built-in integration only).
- License: GPL-3.0 for userspace parts (`LICENSE`), GPL-2.0 for `kernel/`
  (`kernel/LICENSE`), matching upstream KernelSU conventions.
- Status in this project: **evaluated, not adopted.** APatch remains the root
  solution. The legacy built-in integration path (setup.sh, KPROBES-based
  hooks) is documented in the development reports in case it is ever revisited.
  SUSFS was explicitly out of scope and is not included anywhere here.

## How research findings were used

- Requirements checker probes in `src/cli/check.c` → the feature matrix in
  `docs/ABI_COMPATIBILITY.md` and the Tier classification used for fragments.
- Upstream kABI patches → adapted in `patches/` (see their headers for authorship).
- KernelSU-Next legacy analysis → recorded in `docs/DECISIONS.md` (not adopted).
