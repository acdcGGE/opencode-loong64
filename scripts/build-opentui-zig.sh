#!/usr/bin/env bash
# 交叉编译 opentui 0.9.13 / 0.9.15 的 libopentui.so / libopentui.a（loongarch64-linux-gnu.2.36，Zig 0.17.1）
# 用法: build-opentui-zig.sh <version>   例如 0.9.13（opencode 2.5.1）或 0.9.15（cli-rs）
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
WORK=${WORK:-$ROOT/work}
DEPS=${DEPS:-$WORK/deps}
VERSION=${1:?usage: build-opentui-zig.sh <version>}
ZIG=${ZIG_0171:-$DEPS/zig-0.17.1/zig}
SRC=${OPENTUI_SRC:-$WORK/opentui-$VERSION}
TAG="v$VERSION"
PATCH="$ROOT/patches/opentui-loong64.patch"

if [ ! -x "$ZIG" ]; then
  curl -fL --retry 3 -o "$WORK/zig-0.17.1.tar.xz" https://ziglang.org/download/0.17.1/zig-x86_64-linux-0.17.1.tar.xz
  rm -rf "$DEPS/zig-0.17.1"
  mkdir -p "$DEPS/zig-0.17.1"
  tar -xJf "$WORK/zig-0.17.1.tar.xz" -C "$DEPS/zig-0.17.1" --strip-components=1
fi

if [ ! -d "$SRC/packages/native" ]; then
  git clone --depth 1 -b "$TAG" https://github.com/anomalyco/opentui "$SRC"
fi
if git -C "$SRC" apply --reverse --check "$PATCH" >/dev/null 2>&1; then
  echo "opentui patch already applied"
else
  git -C "$SRC" apply "$PATCH"
fi

cd "$SRC/packages/native"
[ -d zig-deps ] || sh scripts/prepare-zig-deps.sh

set +e
"$ZIG" build -Doptimize=ReleaseFast -Dlibrary-target=loongarch64-linux-gnu.2.36 -Dvideo=false
rc=$?
set -e

OUT="$DEPS/opentui-$VERSION"
mkdir -p "$OUT"
pick() {
  local name=$1
  if [ -f "lib/loongarch64-linux-gnu.2.36/$name" ]; then
    install -m644 "lib/loongarch64-linux-gnu.2.36/$name" "$OUT/$name"
  else
    local found
    found=$(find .zig-cache/o -type f -name "$name" -printf '%T@ %p\n' 2>/dev/null | sort -nr | head -1 | cut -d' ' -f2-)
    [ -n "$found" ] || { echo "missing $name (zig build exit $rc)" >&2; exit 1; }
    install -m644 "$found" "$OUT/$name"
  fi
}
pick libopentui.so
if [ "$VERSION" = "0.9.15" ]; then
  pick libopentui.a
  install -m644 include/opentui.h "$OUT/opentui.h"
fi
if [ "$rc" -ne 0 ]; then
  echo "warning: zig build exited $rc (install step may have been blocked); using artifacts from cache" >&2
fi
echo "$OUT"
