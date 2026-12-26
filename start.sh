#!/bin/bash
# SPDX-License-Identifier: MIT
# FogOS one-command build (Moto G34 5G / fogos only), run INSIDE the builder
# container — the single supported build path. All dependencies live in the
# image; the host only gains the gitignored ./kernel-src + ./build-out mounts
# and ./output/fogos-boot.img.
#
# Copy-paste usage (on the host):
#   git clone https://github.com/Eneavryn/fogos-droidspaces.git && cd fogos-droidspaces
#   cp .env.example .env
#   docker compose up -d --build            # podman: add -f compose.podman.yaml
#   docker compose exec builder ./start.sh
#   docker compose down
#
# Defaults build the PINNED validated pair: kernel commit d3802911… (the
# kernel of the official 2026-12-19 fogos nightly, see
# manifests/upstream-versions.yml) + the official boot.img YOU supply in
# ./input/ (stock ramdisk for repacking; nothing is fetched automatically).
# Output: ./output/fogos-boot.img (no root patching is bundled).
#
# Zero required configuration. Optional overrides:
#   KERNEL_BRANCH   kernel branch             (default lineage-24.0)
#   KERNEL_COMMIT   exact kernel commit       (default: validated pin d3802911…)
#   REFRESH=1       build branch tip instead of the pinned commit
#   BOOT_IMG        path to the official boot.img to repack with.
#                   Manual step (the normal path): drop it at
#                   ./input/boot.img — its ramdisk is used for repacking.
#                   The kernel commit stays at the validated pin unless
#                   AUTO_COMMIT=1 (next line) or KERNEL_COMMIT is set.
#   AUTO_COMMIT=1   detect the kernel commit from the supplied boot.img's
#                   banner (-g<short-sha>) and build that instead of the pin.
#                   Opt-in only: newer kernels must be revalidated first
#                   (build + CRC audit + KP boot test), see docs/MAINTENANCE.md.
#   ROM_ZIP         official ROM zip for the stock-module CRC audit
#                   (default: first *.zip in ./input/; without one the
#                   audit is skipped with a warning)
#   PROFILE         config profile            (default standard)
#   JOBS            parallel make jobs        (default nproc, via scripts/build.sh)
#   OUTPUT          final boot.img path       (default ./output/fogos-boot.img)
#
# The script never flashes anything. Final step is yours:
#   fastboot flash boot output/fogos-boot.img && fastboot reboot
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
KERNEL_SRC="${KERNEL_SRC:-/src/kernel}"
KERNEL_BRANCH="${KERNEL_BRANCH:-lineage-24.0}"
KERNEL_COMMIT_EXPLICIT=0; [ -n "${KERNEL_COMMIT+x}" ] && KERNEL_COMMIT_EXPLICIT=1
KERNEL_COMMIT="${KERNEL_COMMIT:-d38029118fc8af277fd95b6ad0b3c98609fc85e0}"
OUT="${OUT:-/src/out}"
CLANG_HOME="${CLANG_HOME:-/opt/clang-r596125}"
PROFILE="${PROFILE:-standard}"
CACHE="${CACHE:-$OUT/quickstart}"
PDG_VERSION="${PDG_VERSION:-2.1.0}"
OUTPUT="${OUTPUT:-$ROOT/output/fogos-boot.img}"
FINAL_IMG="${FINAL_IMG:-$OUTPUT}"
mkdir -p "$CACHE" "$(dirname "$FINAL_IMG")"
step() { echo "[fogos] $*"; }

# --- 0. dependencies come from the container image -------------------------
for c in bc flex bison python3 git curl aarch64-linux-gnu-objcopy; do
  command -v "$c" >/dev/null || { echo "ERROR: missing $c — run this inside the builder container (see header)" >&2; exit 1; }
done

# --- 1. stock boot.img (supplied manually; never fetched) -------------------
fetch_googlesource() { curl -fsSL "$1" | base64 -d > "$2"; }
mkdir -p "$CACHE"
STOCK_BOOT=""
MANUAL_BOOT=0
if [ -n "${BOOT_IMG:-}" ]; then
  [ -f "$BOOT_IMG" ] || { echo "ERROR: BOOT_IMG not found: $BOOT_IMG" >&2; exit 1; }
  STOCK_BOOT="$BOOT_IMG"; MANUAL_BOOT=1
  step "using supplied boot image: $STOCK_BOOT"
elif [ -f "$ROOT/input/boot.img" ]; then
  # manual step: drop the official boot.img in input/ and it is used as-is
  # (no API fetch); its banner selects the kernel commit (see stage 1b)
  STOCK_BOOT="$ROOT/input/boot.img"; MANUAL_BOOT=1
  step "using supplied boot image: $STOCK_BOOT"
elif [ -f "$ROOT/output/boot.img" ]; then
  STOCK_BOOT="$ROOT/output/boot.img"; MANUAL_BOOT=1
  step "using supplied boot image: $STOCK_BOOT"
else
  echo "ERROR: no boot.img supplied." >&2
  echo "Drop the official fogos boot.img at ./input/boot.img (host path)," >&2
  echo "or set BOOT_IMG=/path/to/boot.img. This script never fetches boot images." >&2
  exit 1
fi
[ "$(head -c 8 "$STOCK_BOOT")" = "ANDROID!" ] || { echo "ERROR: not an Android boot image: $STOCK_BOOT" >&2; exit 1; }

# --- 1b. optionally detect kernel commit from the boot.img banner ----------
# Opt-in (AUTO_COMMIT=1) only: the default is the frozen validated pin, since
# newer kernel commits must pass build + audit + KP boot tests before use.
if [ "${AUTO_COMMIT:-}" = 1 ] && [ "$KERNEL_COMMIT_EXPLICIT" = 0 ]; then
  SHORT_SHA="$(python3 - "$STOCK_BOOT" <<'PY'
import re, struct, sys
d = open(sys.argv[1], 'rb').read()
assert d[:8] == b'ANDROID!'
ksize, = struct.unpack_from('<I', d, 8)
kernel = d[4096:4096 + ksize]
short = ''
for m in re.finditer(rb'Linux version [^\x00]{0,300}', kernel):
    mm = re.search(r'-g([0-9a-f]{8,40})', m.group(0).decode('utf-8', 'replace'))
    if mm:
        short = mm.group(1); break
print(short)
PY
)"
  if [ -n "$SHORT_SHA" ]; then
    FULL_SHA="$(curl -fsSL "https://api.github.com/repos/LineageOS/android_kernel_motorola_sm6375/commits/$SHORT_SHA" | python3 -c 'import json,sys; print(json.load(sys.stdin).get("sha",""))')"
    if [ -n "$FULL_SHA" ]; then
      KERNEL_COMMIT="$FULL_SHA"
      step "auto-detected kernel commit from boot.img banner: $FULL_SHA"
    else
      echo "[fogos] WARNING: could not resolve banner short-sha $SHORT_SHA; keeping pinned commit" >&2
    fi
  else
    echo "[fogos] WARNING: no commit hash found in boot.img banner; keeping pinned commit" >&2
  fi
fi

# --- 2. kernel source: pinned validated commit by default ------------------
if [ ! -d "$KERNEL_SRC/.git" ]; then
  step "cloning LineageOS kernel ($KERNEL_BRANCH, blobless)"
  git clone --depth 1 --filter=blob:none --single-branch -b "$KERNEL_BRANCH" \
    https://github.com/LineageOS/android_kernel_motorola_sm6375 "$KERNEL_SRC"
fi
checkout_ref="$KERNEL_COMMIT"
[ "${REFRESH:-}" = "1" ] && checkout_ref="$KERNEL_BRANCH"
step "updating kernel checkout to $checkout_ref"
git -C "$KERNEL_SRC" fetch --depth 1 origin "$checkout_ref" || git -C "$KERNEL_SRC" fetch origin "$checkout_ref"
git -C "$KERNEL_SRC" reset --hard -q HEAD   # drop previously applied FogOS patches; reapplied below
git -C "$KERNEL_SRC" checkout -q "$checkout_ref"
KERNEL_COMMIT_RESOLVED="$(git -C "$KERNEL_SRC" rev-parse HEAD)"
step "kernel source: $KERNEL_COMMIT_RESOLVED"

# --- 3. patches, toolchain, configure, build ------------------------------
step "applying FogOS kABI patches"
KERNEL_SRC="$KERNEL_SRC" "$ROOT/scripts/apply-patches.sh"
step "provisioning pinned Clang toolchain (one-time)"
CLANG_HOME="$CLANG_HOME" "$ROOT/scripts/provision-toolchain.sh"
step "configuring (PROFILE=$PROFILE)"
KERNEL_SRC="$KERNEL_SRC" OUT="$OUT" CLANG_HOME="$CLANG_HOME" PROFILE="$PROFILE" "$ROOT/scripts/configure.sh"
step "building kernel (this takes a few minutes)"
KERNEL_SRC="$KERNEL_SRC" OUT="$OUT" CLANG_HOME="$CLANG_HOME" "$ROOT/scripts/build.sh"
IMAGE="$OUT/arch/arm64/boot/Image"
test -f "$IMAGE" || { echo "ERROR: built Image not found at $IMAGE" >&2; exit 1; }

# --- 4. repack: new kernel + stock ramdisk/header values ------------------
step "repacking boot image (new kernel, stock ramdisk)"
MKBOOTIMG_SRC="$CACHE/tools/mkbootimg-src"
if [ ! -f "$MKBOOTIMG_SRC/mkbootimg.py" ]; then
  # plain clone (repo is tiny): mkbootimg.py imports its sibling gki/ package,
  # and sparse-checkout semantics vary across git versions — don't rely on them
  rm -rf "$MKBOOTIMG_SRC"
  git clone --depth 1 --filter=blob:none https://android.googlesource.com/platform/system/tools/mkbootimg "$MKBOOTIMG_SRC"
fi
fetch_googlesource "https://android.googlesource.com/platform/external/avb/+/refs/heads/main/avbtool.py?format=TEXT" "$CACHE/tools/avbtool.py"
python3 - "$STOCK_BOOT" "$CACHE" <<'PY'
import struct, sys, math
src, outdir = sys.argv[1], sys.argv[2]
d = open(src, 'rb').read()
assert d[:8] == b'ANDROID!', 'not an Android boot image'
ksize, rsize, osver = struct.unpack_from('<III', d, 8)
page = 4096
roff = page + math.ceil(ksize / page) * page
open(outdir + '/ramdisk', 'wb').write(d[roff:roff + rsize])
cmdline = d[44:44 + 1536].split(b'\0')[0].decode('utf-8', 'replace')
major = (osver >> 25) & 0x7F; minor = (osver >> 18) & 0x7F; patch = (osver >> 11) & 0x7F
year = 2000 + ((osver >> 4) & 0x7F); month = osver & 0xF
open(outdir + '/os_version.txt', 'w').write(f"{major}.{minor}.{patch}")
open(outdir + '/os_patch_level.txt', 'w').write(f"{year}-{month:02d}")
open(outdir + '/cmdline.txt', 'w').write(cmdline)
print(f"stock header: kernel={ksize} ramdisk={rsize} os={major}.{minor}.{patch} patch={year}-{month:02d} cmdline={cmdline!r}")
PY
OS_VERSION="$(cat "$CACHE/os_version.txt")"
OS_PATCH_LEVEL="$(cat "$CACHE/os_patch_level.txt")"
CMDLINE="$(cat "$CACHE/cmdline.txt")"
REPACKED="$CACHE/fogos-repacked-boot.img"
python3 "$MKBOOTIMG_SRC/mkbootimg.py" --header_version 3 \
  --os_version "$OS_VERSION" --os_patch_level "$OS_PATCH_LEVEL" \
  --kernel "$IMAGE" --ramdisk "$CACHE/ramdisk" --cmdline "$CMDLINE" -o "$REPACKED"
python3 "$CACHE/tools/avbtool.py" add_hash_footer --image "$REPACKED" \
  --partition_name boot --partition_size "$(stat -c%s "$STOCK_BOOT")" --algorithm NONE
cp "$REPACKED" "$FINAL_IMG"
step "final image: $FINAL_IMG"

# --- 5. stock-module CRC audit (when the ROM zip is supplied) --------------
ROM_ZIP_FILE=""
if [ -n "${ROM_ZIP:-}" ]; then
  [ -f "$ROM_ZIP" ] || { echo "ERROR: ROM_ZIP not found: $ROM_ZIP" >&2; exit 1; }
  ROM_ZIP_FILE="$ROM_ZIP"
else
  for cand in "$ROOT"/input/*.zip; do [ -f "$cand" ] && ROM_ZIP_FILE="$cand" && break; done
fi
if [ -n "$ROM_ZIP_FILE" ]; then
  step "auditing stock modules from $(basename "$ROM_ZIP_FILE")"
  case "$(basename "$ROM_ZIP_FILE")" in
    lineage-24.0-20261219-nightly-fogos-signed.zip)
      EXPECTED_ZIP_SHA256="60998f3c82ebd507d75e0e608d28296478232a7f3a8f9e0ae52a2dcda0590305" ;;
    lineage-24.0-20261226-nightly-fogos-signed.zip)
      EXPECTED_ZIP_SHA256="0603bf152b653109f4cf3ee5e2037e1b119f3678c6392e5eca3c7f7ac2959d40" ;;
    *) EXPECTED_ZIP_SHA256="" ;;
  esac
  if [ -n "$EXPECTED_ZIP_SHA256" ]; then
    ACTUAL_ZIP_SHA256="$(sha256sum "$ROM_ZIP_FILE" | awk '{print $1}')"
    [ "$ACTUAL_ZIP_SHA256" = "$EXPECTED_ZIP_SHA256" ] || { echo "ERROR: ROM zip sha256 mismatch (got $ACTUAL_ZIP_SHA256, want $EXPECTED_ZIP_SHA256)" >&2; exit 1; }
    step "ROM zip verified (sha256 $EXPECTED_ZIP_SHA256)"
  fi
  AUDIT_DIR="$CACHE/audit"
  mkdir -p "$AUDIT_DIR"
  if [ ! -f "$AUDIT_DIR/payload.bin" ]; then
    python3 - "$ROM_ZIP_FILE" "$AUDIT_DIR" <<'PY'
import sys, zipfile
zipfile.ZipFile(sys.argv[1]).extract('payload.bin', sys.argv[2])
PY
  fi
  PDG="$CACHE/tools/payload-dumper-go"
  if [ ! -x "$PDG" ]; then
    case "$(uname -m)" in
      x86_64) pdg_arch=amd64 ;;
      aarch64|arm64) pdg_arch=arm64 ;;
      *) echo "ERROR: unsupported host arch $(uname -m) for payload-dumper-go" >&2; exit 1 ;;
    esac
    curl -fSL -o "$CACHE/tools/pdg.tar.gz" "https://github.com/ssut/payload-dumper-go/releases/download/$PDG_VERSION/payload-dumper-go_${PDG_VERSION}_linux_${pdg_arch}.tar.gz"
    tar xzf "$CACHE/tools/pdg.tar.gz" -C "$CACHE/tools" payload-dumper-go
    chmod +x "$PDG"
  fi
  if [ ! -f "$AUDIT_DIR/vendor.img" ]; then
    "$PDG" -p vendor -o "$AUDIT_DIR" "$AUDIT_DIR/payload.bin"
  fi
  VENDOR_IMG="$AUDIT_DIR/vendor.img"
  test -f "$VENDOR_IMG" || { echo "ERROR: vendor.img not extracted from payload" >&2; exit 1; }
  FS_DIR="$AUDIT_DIR/vendor-fs"
  mkdir -p "$FS_DIR"
  FIRST_KO="$(find "$FS_DIR" -name '*.ko' 2>/dev/null | head -1)"
  if [ -z "$FIRST_KO" ]; then
    step "extracting vendor modules"
    extracted=0
    if command -v debugfs >/dev/null && debugfs -R "stats" "$VENDOR_IMG" >/dev/null 2>&1; then
      debugfs -R "rdump /lib/modules $FS_DIR" "$VENDOR_IMG" >/dev/null 2>&1 && extracted=1 || true
    fi
    if [ "$extracted" = 0 ] && command -v fsck.erofs >/dev/null; then
      fsck.erofs --extract="$FS_DIR" "$VENDOR_IMG" >/dev/null 2>&1 && extracted=1 || true
    fi
    if [ "$extracted" = 0 ] && command -v 7z >/dev/null; then
      7z x -o"$FS_DIR" "$VENDOR_IMG" >/dev/null 2>&1 && extracted=1 || true
    fi
    FIRST_KO="$(find "$FS_DIR" -name '*.ko' 2>/dev/null | head -1)"
    [ -n "$FIRST_KO" ] || { echo "ERROR: could not extract vendor modules (tried debugfs, fsck.erofs, 7z)" >&2; exit 1; }
  fi
  MODS_DIR="$(dirname "$FIRST_KO")"
  step "auditing $(find "$MODS_DIR" -maxdepth 1 -name '*.ko' | wc -l) stock modules against the built kernel"
  OBJCOPY_PATH="$CLANG_HOME/bin/llvm-objcopy"
  [ -x "$OBJCOPY_PATH" ] || OBJCOPY_PATH="$(command -v llvm-objcopy || true)"
  python3 "$ROOT/scripts/audit-stock-modules.py" --modules-dir "$MODS_DIR" \
    --symvers "$OUT/Module.symvers" --llvm-objcopy "$OBJCOPY_PATH" || {
    echo "ERROR: stock-module audit FAILED — do not flash $FINAL_IMG" >&2; exit 1; }
  step "stock-module audit passed (all modules compatible)"
else
  echo "[fogos] WARNING: no ROM zip in input/ — skipping stock-module audit (image is unaudited)" >&2
fi

# --- 6. summary ------------------------------------------------------------
step "kernel commit : $KERNEL_COMMIT_RESOLVED"
step "profile       : $PROFILE"
step "final image   : $FINAL_IMG"
sha256sum "$FINAL_IMG"
echo
echo "Flash it on the host (boot partition only; image is in the repo root):"
echo "  adb reboot bootloader"
echo "  fastboot flash boot ./$(basename "$FINAL_IMG")"
echo "  fastboot reboot"
