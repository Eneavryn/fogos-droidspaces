#!/bin/bash
# SPDX-License-Identifier: MIT
# Provision the exact Android clang r596125 toolchain used for the validated builds.
# Idempotent: if $CLANG_HOME/bin/clang already reports LLVM commit de03d430, do nothing.
# CLANG_HOME default: /opt/clang-r596125 (the Compose clang-cache volume mount point).
set -euo pipefail
CLANG_HOME="${CLANG_HOME:-/opt/clang-r596125}"
EXPECTED_LLVM_COMMIT="de03d430485c884861198b25459851f429cbdbad"
PINNED_COMMIT="5e4b54aee3d36418fdcd9b2e3e86eca62a30f36c"
CLANG_REPO="https://android.googlesource.com/platform/prebuilts/clang/host/linux-x86"

if [ -x "$CLANG_HOME/bin/clang" ] && "$CLANG_HOME/bin/clang" --version 2>/dev/null | grep -q "$EXPECTED_LLVM_COMMIT"; then
  echo "toolchain already provisioned: $CLANG_HOME"
  "$CLANG_HOME/bin/clang" --version | head -1
  exit 0
fi

TMPDIR_WORK="$(mktemp -d)"
trap 'rm -rf "$TMPDIR_WORK"' EXIT
echo "cloning $CLANG_REPO (branch main-kernel, sparse clang-r596125) ..."
git clone --depth 1 --filter=blob:none --sparse -b main-kernel "$CLANG_REPO" "$TMPDIR_WORK/clang-host"
cd "$TMPDIR_WORK/clang-host"
# Pin to the exact commit used for the validated builds when available in the shallow clone.
if git cat-file -e "$PINNED_COMMIT" 2>/dev/null; then
  git checkout "$PINNED_COMMIT"
  echo "checked out pinned commit $PINNED_COMMIT"
else
  echo "WARNING: pinned commit $PINNED_COMMIT not present in shallow clone; using branch tip $(git rev-parse HEAD)"
fi
git sparse-checkout set clang-r596125
git checkout HEAD -- .
mkdir -p "$CLANG_HOME"
cp -a clang-r596125/. "$CLANG_HOME"/

if ! "$CLANG_HOME/bin/clang" --version 2>/dev/null | grep -q "$EXPECTED_LLVM_COMMIT"; then
  echo "ERROR: provisioned clang does not report expected LLVM commit $EXPECTED_LLVM_COMMIT" >&2
  "$CLANG_HOME/bin/clang" --version >&2 || true
  exit 1
fi
echo "toolchain provisioned: $CLANG_HOME"
"$CLANG_HOME/bin/clang" --version | head -1
