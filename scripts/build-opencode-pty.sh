#!/usr/bin/env bash
# 交叉编译 opencode 2.5.1 的 process-daemon（opencode-pty，Rust + Ghostty libghostty-vt / Zig 0.16.0）
# 需要已应用 opencode-2.5.1-loong64.patch 的源码（build.rs 增加了 loongarch64-linux-gnu 的 zig target）。
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
WORK=${WORK:-$ROOT/work}
DEPS=${DEPS:-$WORK/deps}
OC_VERSION=${OC_VERSION:-2.5.1}
OC_SRC=${OC_SRC:-$WORK/opencode-$OC_VERSION}
DAEMON="${DAEMON_SRC:-$OC_SRC/packages/process-daemon}"
TARGET_DIR=${PTY_TARGET_DIR:-$WORK/process-daemon-target}
ZIG=${ZIG_0160:-$DEPS/zig-0.16.0/zig}
ZIG_DIR=$(dirname "$ZIG")

CROSS_CC=${CROSS_CC:-loongarch64-linux-gnu-gcc}
CROSS_CXX=${CROSS_CXX:-loongarch64-linux-gnu-g++}
CROSS_AR=${CROSS_AR:-loongarch64-linux-gnu-ar}

[ -f "$DAEMON/Cargo.toml" ] || { echo "process-daemon source not found: $DAEMON (run build-opencode-251.sh first / set OC_SRC)" >&2; exit 1; }

if [ ! -x "$ZIG" ]; then
  curl -fL --retry 3 -o "$WORK/zig-0.16.0.tar.xz" https://ziglang.org/download/0.16.0/zig-x86_64-linux-0.16.0.tar.xz
  rm -rf "$DEPS/zig-0.16.0"
  mkdir -p "$DEPS/zig-0.16.0"
  tar -xJf "$WORK/zig-0.16.0.tar.xz" -C "$DEPS/zig-0.16.0" --strip-components=1
fi

# 某些只读/受限文件系统不允许设置时间戳，Zig 的 Io.Dir.updateFile 会因此 PermissionDenied；此时忽略时间戳设置失败。
if ! (touch "$WORK/.utime-test" 2>/dev/null && touch -d '2020-01-01' "$WORK/.utime-test" 2>/dev/null); then
  python3 - "$ZIG_DIR/lib/std/Io/Dir.zig" <<'PY'
import sys
p = sys.argv[1]
s = open(p).read()
old = '''    try file_writer.file.setTimestamps(io, .{
        .access_timestamp = .init(src_stat.atime),
        .modify_timestamp = .init(src_stat.mtime),
    });
'''
new = '''    file_writer.file.setTimestamps(io, .{
        .access_timestamp = .init(src_stat.atime),
        .modify_timestamp = .init(src_stat.mtime),
    }) catch {};
'''
if old in s:
    open(p, 'w').write(s.replace(old, new, 1))
PY
fi
rm -f "$WORK/.utime-test"

# Ghostty 的嵌套 Zig 依赖（arocc / zigimg）先通过本地目录缓存到 Zig 全局缓存，避免 zig git/https 抓取问题。
PREF="${ZIG_PREFETCH:-$WORK/zig-prefetch}"
mkdir -p "$PREF"
if [ ! -d "$PREF/arocc" ]; then
  curl -fL --retry 3 -o "$WORK/arocc.tar.gz" https://github.com/vancluever/arocc/archive/ecbc5c799574e0da2758a961b12efa586007f03c.tar.gz
  mkdir -p "$PREF/arocc"
  tar -xzf "$WORK/arocc.tar.gz" -C "$PREF/arocc" --strip-components=1
fi
(cd "$PREF/arocc" && "$ZIG" fetch . >/dev/null)
if [ ! -d "$PREF/zigimg/.git" ]; then
  git clone -q https://github.com/zigimg/zigimg "$PREF/zigimg"
  git -C "$PREF/zigimg" checkout -q d695acd97c02e57bb151e8f659d1280f5cd6ca70
fi
(cd "$PREF/zigimg" && "$ZIG" fetch . >/dev/null)

mkdir -p "$WORK/bin"
ln -sf "$ZIG" "$WORK/bin/zig"
export PATH="$WORK/bin:$PATH"

if [ -n "${RUST_TOOLCHAIN:-}" ]; then
  export RUSTUP_TOOLCHAIN="$RUST_TOOLCHAIN"
fi
rustup target add loongarch64-unknown-linux-gnu >/dev/null 2>&1 || true

cd "$DAEMON"
export CARGO_TARGET_DIR="$TARGET_DIR"
export CC_loongarch64_unknown_linux_gnu="$CROSS_CC"
export CXX_loongarch64_unknown_linux_gnu="$CROSS_CXX"
export AR_loongarch64_unknown_linux_gnu="$CROSS_AR"
export CARGO_TARGET_LOONGARCH64_UNKNOWN_LINUX_GNU_LINKER="$CROSS_CC"
CARGO_TARGET_DIR="$TARGET_DIR" cargo build --release --target loongarch64-unknown-linux-gnu

BIN="$TARGET_DIR/loongarch64-unknown-linux-gnu/release/opencode-pty"
[ -x "$BIN" ] || { echo "opencode-pty not found: $BIN" >&2; exit 1; }
mkdir -p "$DEPS/opencode-pty"
install -m755 "$BIN" "$DEPS/opencode-pty/opencode-pty"
echo "$DEPS/opencode-pty/opencode-pty"
