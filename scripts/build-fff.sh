#!/usr/bin/env bash
# 交叉编译 fff v0.10.5 的 libfff_c.so（loongarch64-unknown-linux-gnu）
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
WORK=${WORK:-$ROOT/work}
DEPS=${DEPS:-$WORK/deps}
FFF_TAG=${FFF_TAG:-v0.10.5}
FFF_REPO=${FFF_REPO:-https://github.com/dmtrKovalenko/fff}
SRC=${FFF_SRC:-$WORK/fff}
TARGET_DIR=${CARGO_TARGET_DIR:-$WORK/fff-target}

CROSS_CC=${CROSS_CC:-loongarch64-linux-gnu-gcc}
CROSS_CXX=${CROSS_CXX:-loongarch64-linux-gnu-g++}
CROSS_AR=${CROSS_AR:-loongarch64-linux-gnu-ar}

command -v cargo >/dev/null 2>&1 || { echo "cargo not found" >&2; exit 1; }
command -v "$CROSS_CC" >/dev/null 2>&1 || { echo "cross cc not found: $CROSS_CC" >&2; exit 1; }

if [ ! -f "$SRC/crates/fff-c/Cargo.toml" ]; then
  git clone --depth 1 -b "$FFF_TAG" "$FFF_REPO" "$SRC"
fi

rustup target add loongarch64-unknown-linux-gnu >/dev/null 2>&1 || true

cd "$SRC"
export CARGO_TARGET_DIR="$TARGET_DIR"
export CC_loongarch64_unknown_linux_gnu="$CROSS_CC"
export CXX_loongarch64_unknown_linux_gnu="$CROSS_CXX"
export AR_loongarch64_unknown_linux_gnu="$CROSS_AR"
export CARGO_TARGET_LOONGARCH64_UNKNOWN_LINUX_GNU_LINKER="$CROSS_CC"

cargo build -p fff-c --release --target loongarch64-unknown-linux-gnu

LIB="$TARGET_DIR/loongarch64-unknown-linux-gnu/release/libfff_c.so"
[ -f "$LIB" ] || { echo "libfff_c.so not found: $LIB" >&2; exit 1; }
mkdir -p "$DEPS/fff"
install -m644 "$LIB" "$DEPS/fff/libfff_c.so"
echo "$DEPS/fff/libfff_c.so"
