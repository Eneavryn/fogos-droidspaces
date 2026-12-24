# Building

> Fastest path: inside the builder container, `./start.sh`
> automates everything below (latest source + OTA → `output/fogos-boot.img`).
> The manual steps that follow document what it does, for when you need control.

## 1. Obtain the upstream source

Validated against LineageOS 24.0 for fogos at kernel commit
`d38029118fc8af277fd95b6ad0b3c98609fc85e0`:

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
and `final` (experimental; breaks stock-module compatibility — see ABI doc).

## KernelSU-Next variant (optional, separate)

The alternative built-in KernelSU-Next root path lives entirely under
`kernelsu-next/` — its own config fragment, integration/build scripts,
Docker definitions and documentation ([`kernelsu-next/README.md`](../kernelsu-next/README.md)).
It is **not** the default: APatch (step 6 below) is. Do not combine both
root solutions in one image, and re-run the full CRC audit
(`docs/ABI_COMPATIBILITY.md`) before considering any device use of the
variant. SUSFS is explicitly out of scope.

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

## 6. Packaging and APatch (separate stage, not scripted here)

Repack the same boot header/ramdisk from a stock boot image of the *same*
LineageOS build with the new `Image` (mkbootimg, header v3), then patch it
with APatch (Manager app, or `./apatch-patch.sh <boot.img> <output-dir>` —
patch *after* repacking, never before). Flash the APatch output to the
`boot` partition only.
Do not flash a kernel whose CRC audit (step 5) reports changed CRCs unless
you also replace vendor modules with ones rebuilt from the same tree.
