# Building

> Fastest path: drop the official `boot.img` in `./input/`, then inside the
> builder container `./start.sh` automates everything below (frozen pinned
> source → `output/fogos-boot.img`). The banner commit of a supplied image
> is only followed with `AUTO_COMMIT=1` — newer kernels need revalidation
> first (see `docs/DECISIONS.md`).
> The manual steps that follow document what it does, for when you need control.

## 1. Obtain the upstream source

Validated against LineageOS 24.0 for fogos at kernel commit
`d38029118fc8af277fd95b6ad0b3c98609fc85e0` (the kernel of the official
2026-12-19 fogos nightly; `start.sh` defaults to this pin — branch tip is
available via `REFRESH=1` after revalidation, see `docs/MAINTENANCE.md`).
The stock `boot.img` is never fetched automatically: supply the official
image from the matching build at `./input/boot.img` (see `./start.sh` header).

```bash
git clone https://github.com/LineageOS/android_kernel_motorola_sm6375 kernel-src
git -C kernel-src checkout d38029118fc8af277fd95b6ad0b3c98609fc85e0
```

Device configuration fragments used by the merge live in that tree at
`arch/arm64/configs/vendor/` (see `manifests/upstream-versions.yml`).

## 2. Apply the customization layer

```bash
KERNEL_SRC=./kernel-src ./scripts/apply-patches.sh
```

This applies `patches/0001-sysvipc-kabi.patch` and
`patches/0002-posix-mqueue-kabi.patch` (idempotent; safe to re-run).
The patches move `task_struct` SysV×IPC fields and `user_struct.mq_bytes`
into existing `ANDROID_KABI_RESERVE` padding so enabling
`CONFIG_SYSVIPC`/`CONFIG_POSIX_MQUEUE` does not shift any exported
structure layout. Without them the options must not be enabled on this
QGKI kernel (vendor modules would fail MODVERSIONS checks).

## 3. Configure

`scripts/configure.sh` runs the exact validated LineageOS merge chain
(`holi-qgki_defconfig` → lineage fragment → fogos fragment → core fragment →
extended → standard/final) using the same make variables as LineageOS'
`kernel.mk` (`ARCH=arm64 CLANG_TRIPLE=aarch64-linux-gnu-
CROSS_COMPILE=aarch64-linux-gnu- CC=clang LD=ld.lld`):

```bash
KERNEL_SRC=/src/kernel OUT=/src/out PROFILE=standard ./scripts/configure.sh
```

Profiles: `core` (6 options), `extended`, `standard` (default, recommended),
`standard-pids` (standard + pids/freezer slot-swap — see
`configs/droidspaces-pids-swap.config`), and `final` (experimental; breaks
stock-module compatibility — see ABI doc).

## 4. Build

```bash
KERNEL_SRC=/src/kernel OUT=/src/out ./scripts/build.sh
```

Produces `Image`, all configured modules (60 `.ko` for fogos), DTBs, and
`Module.symvers` under `$OUT`. A full build takes ~10 minutes on 12 cores.

## 5. Validate ABI compatibility (before packaging anything)

```bash
# 1) symbol-level comparison vs a reference build
python3 scripts/abi-compare.py REFERENCE.symvers $OUT/Module.symvers

# 2) exact stock-module audit (needs modules extracted from the matching OTA)
python3 scripts/audit-stock-modules.py \
  --modules-dir <stock-modules-dir> --symvers $OUT/Module.symvers
```

See `docs/ABI_COMPATIBILITY.md` for extraction of stock modules from an OTA
package (`payload.bin` → `vendor.img` → `/lib/modules`) and interpretation.
`start.sh` runs this audit automatically when the matching ROM zip is
present in `./input/` (and fails the run if it reports any incompatible
module).

## 6. Packaging (repack only; root patching not bundled)

Repack the same boot header/ramdisk from a stock boot image of the *same*
LineageOS build with the new `Image` (mkbootimg, header v3) — `start.sh`
does exactly this and writes `output/fogos-boot.img`. No root-patching
step is included at this time (decision deferred). Flash the `boot`
partition only.
Do not flash a kernel whose CRC audit (step 5) reports changed CRCs unless
you also replace vendor modules with ones rebuilt from the same tree.
