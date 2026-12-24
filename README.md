# FogOS DroidSpaces

Downstream customization of the LineageOS Moto G34 5G (`fogos`, Qualcomm SM6375)
kernel that adds [DroidSpaces](https://github.com/ravindu644/Droidspaces-OSS)
container support while preserving compatibility with the stock LineageOS
vendor kernel modules.

LineageOS maintains the upstream kernel and device support. This repository
maintains only our customization layer: two KABI compatibility patches, kernel
configuration fragments, build/validation scripts, container definitions, and
the device-specific evidence behind them. It contains no kernel source tree,
no toolchain binaries, and no Android images.

**This repository is the canonical FogOS DroidSpaces project.** A separate
local development workspace (not published) holds upstream checkouts, the
Clang toolchain, build outputs and stock-module evidence used to produce and
validate the configurations here; this repository references it only through
configurable paths (`.env.example`) and never depends on its layout.
Third-party research snapshots live under `research/` (see
`research/README.md`); they are reference material, not part of the
customization layer.

## Status

| Candidate | Compiled | Stock-module CRC audit | Boot-tested |
|---|---|---|---|
| Core (6 options + kABI patches) | yes | 60/60 compatible | yes (reported, Dec 2026) |
| Extended | yes | 60/60 compatible | not yet |
| **Standard (default)** | yes | **60/60 compatible** | **not yet** |
| Final (experimental) | yes | 0/60 compatible | no — needs all-partition flash |

The **Standard** profile (Extended + `CONFIG_FHANDLE=y` +
`CONFIG_FW_LOADER_COMPRESS=y`) is the default configuration, paired with
**APatch** root (boot-image patching after repacking; see
`docs/BUILDING.md`). See `docs/ABI_COMPATIBILITY.md` for the evidence and
`docs/DECISIONS.md` for why `CGROUP_PIDS` and nftables are excluded.

KernelSU-Next remains available as a separate optional variant under
[`kernelsu-next/`](kernelsu-next/README.md) — own scripts, Docker
definitions and documentation — but it is **not** the default root
solution; see that directory for why, including the hook-mode decision
for this kernel.

## Quick start

There is exactly one build path: the Compose builder container (Docker or
Podman — dependencies live in the image, nothing is installed on the host).
One script inside it fetches the latest LineageOS fogos kernel source and
matching nightly OTA, builds the Standard profile, and produces a flashable
`./output/fogos-boot.img` (APatch-patched if you provide a SuperKey;
override the destination with `OUTPUT=...`):

```bash
git clone https://github.com/Eneavryn/fogos-droidspaces.git && cd fogos-droidspaces
cp .env.example .env
docker compose up -d --build
docker compose exec builder ./start.sh
docker compose down
```

Podman users: add `-f compose.podman.yaml` to every compose command so files
created in bind mounts keep your host UID/GID. Overrides (kernel
commit/branch, OTA date/zip, SuperKey, …) are documented in the script
header. See `docs/CONTAINER.md` for the environment design.

## Documentation

- [Building](docs/BUILDING.md) — upstream source, patch/config application, build commands
- [Container environment](docs/CONTAINER.md) — Dockerfile/Compose design and lifecycle
- [Device notes](docs/DEVICE.md) — fogos boot structure, partitions, platform quirks
- [ABI compatibility](docs/ABI_COMPATIBILITY.md) — methodology and measured results
- [Decisions](docs/DECISIONS.md) — why features were included or excluded
- [Maintenance](docs/MAINTENANCE.md) — updating for future LineageOS releases
- [KernelSU-Next variant](kernelsu-next/README.md) — optional alternative root path (separate build/Docker/docs)
- [Edge cases](docs/EDGE-CASES.md) — build-environment traps and workarounds
- [Compatibility summary](reports/compatibility-summary.md) — compact evidence tables
- [Upstream versions](manifests/upstream-versions.yml) — exact pins
- [Research snapshots](research/README.md) — upstream DroidSpaces/KernelSU-Next sources as investigated

## Maintenance workflow

Clone this repository → obtain the maintained LineageOS fogos source →
configure paths (`.env`) → start the Compose builder → provision the pinned
toolchain → apply patches → merge the Standard configuration → build →
extract the new release's stock modules → run the CRC audit → package and
test. Details: `docs/MAINTENANCE.md`. Improvements land here first; the
development workspace is only a local build environment.

## Licensing

Original project material (scripts, documentation, configuration fragments) is
MIT-licensed (see `LICENSE`). The KABI patches in `patches/` are modifications
of Linux kernel source and remain under GPL-2.0; see `NOTICE.md`.
