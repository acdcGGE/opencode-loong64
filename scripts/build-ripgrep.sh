#!/usr/bin/env bash
# 交叉编译 ripgrep 16.0.0（loongarch64-unknown-linux-gnu），供 opencode 2.5.1 内嵌
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
WORK=${WORK:-$ROOT/work}
DEPS=${DEPS:-$WORK/deps}
RG_VERSION=${RG_VERSION:-16.0.0}
SRC=${RIPGREP_SRC:-$WORK/ripgrep}
TARGET_DIR=${RG_TARGET_DIR:-$WORK/ripgrep-target}

CROSS_CC=${CROSS_CC:-loongarch64-linux-gnu-gcc}
CROSS_AR=${CROSS_AR:-loongarch64-linux-gnu-ar}

if [ ! -f "$SRC/crates/core/Cargo.toml" ]; then
  git clone --depth 1 -b "$RG_VERSION" https://github.com/BurntSushi/ripgrep "$SRC"
fi

if [ -n "${RUST_TOOLCHAIN:-}" ]; then
  export RUSTUP_TOOLCHAIN="$RUST_TOOLCHAIN"
fi
rustup target add loongarch64-unknown-linux-gnu >/dev/null 2>&1 || true

cd "$SRC"
export CARGO_TARGET_DIR="$TARGET_DIR"
export CC_loongarch64_unknown_linux_gnu="$CROSS_CC"
export AR_loongarch64_unknown_linux_gnu="$CROSS_AR"
export CARGO_TARGET_LOONGARCH64_UNKNOWN_LINUX_GNU_LINKER="$CROSS_CC"

cargo build --release --target loongarch64-unknown-linux-gnu -p ripgrep

BIN="$TARGET_DIR/loongarch64-unknown-linux-gnu/release/rg"
[ -x "$BIN" ] || { echo "rg not found: $BIN" >&2; exit 1; }
mkdir -p "$DEPS/ripgrep"
install -m755 "$BIN" "$DEPS/ripgrep/rg"
echo "$DEPS/ripgrep/rg"
