#!/usr/bin/env bash
# 交叉编译 bun-pty 0.4.11 的 rust-pty 原生库（librust_pty.so，loongarch64）
# bun-pty 依赖的 portable-pty 0.8.1 固定 nix 0.25.1，该版本缺少 loongarch64 的 ioctl cfg，先打补丁再编译。
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
WORK=${WORK:-$ROOT/work}
DEPS=${DEPS:-$WORK/deps}
SRC=${BUN_PTY_SRC:-$WORK/bun-pty}
NIX_SRC=${NIX_SRC:-$WORK/nix-0.25.1}
TARGET_DIR=${BUN_PTY_TARGET_DIR:-$WORK/bun-pty-target}

CROSS_CC=${CROSS_CC:-loongarch64-linux-gnu-gcc}
CROSS_AR=${CROSS_AR:-loongarch64-linux-gnu-ar}

if [ ! -f "$SRC/rust-pty/Cargo.toml" ]; then
  git clone --depth 1 -b v0.4.11 https://github.com/sursaone/bun-pty "$SRC"
fi

if [ ! -f "$NIX_SRC/src/lib.rs" ]; then
  mkdir -p "$NIX_SRC"
  curl -fL --retry 3 -o "$WORK/nix-0.25.1.crate" https://static.crates.io/crates/nix/nix-0.25.1.crate
  tar -xzf "$WORK/nix-0.25.1.crate" -C "$NIX_SRC" --strip-components=1
fi
if ! grep -q 'loongarch64' "$NIX_SRC/src/sys/ioctl/linux.rs"; then
  patch -d "$NIX_SRC" -p1 < "$ROOT/patches/nix-0.25.1-loongarch64.patch"
fi

if [ -n "${RUST_TOOLCHAIN:-}" ]; then
  export RUSTUP_TOOLCHAIN="$RUST_TOOLCHAIN"
fi
rustup target add loongarch64-unknown-linux-gnu >/dev/null 2>&1 || true

cd "$SRC/rust-pty"
export CARGO_TARGET_DIR="$TARGET_DIR"
export CC_loongarch64_unknown_linux_gnu="$CROSS_CC"
export AR_loongarch64_unknown_linux_gnu="$CROSS_AR"
export CARGO_TARGET_LOONGARCH64_UNKNOWN_LINUX_GNU_LINKER="$CROSS_CC"

cargo build --release --target loongarch64-unknown-linux-gnu \
  --config "patch.crates-io.nix.path=\"$NIX_SRC\""

LIB="$TARGET_DIR/loongarch64-unknown-linux-gnu/release/librust_pty.so"
[ -f "$LIB" ] || { echo "librust_pty.so not found: $LIB" >&2; exit 1; }
mkdir -p "$DEPS/bun-pty"
install -m755 "$LIB" "$DEPS/bun-pty/librust_pty.so"
echo "$DEPS/bun-pty/librust_pty.so"
