#!/usr/bin/env bash
# 准备 opencode loong64 构建所需全部原生依赖到 work/deps
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
WORK=${WORK:-$ROOT/work}
DEPS=${DEPS:-$WORK/deps}
mkdir -p "$WORK" "$DEPS"

# 1. bun 1.4.0 (loong64, 预编译，phorcys/bun-loong64)
if [ ! -x "$DEPS/bun/bun" ]; then
  "$ROOT/scripts/fetch-bun.sh" "$DEPS/bun"
fi

# 2. 宿主机 bun 1.4.5 (x86_64，用于安装 JS 依赖与构建 Web UI)
if [ ! -x "$DEPS/bun-host/bun" ]; then
  curl -fL --retry 3 -o "$WORK/bun-host.tgz" https://registry.npmjs.org/@oven/bun-linux-x64/-/bun-linux-x64-1.4.5.tgz
  rm -rf "$WORK/bun-host-x"
  mkdir -p "$WORK/bun-host-x"
  tar -xzmf "$WORK/bun-host.tgz" -C "$WORK/bun-host-x"
  mkdir -p "$DEPS/bun-host"
  install -m755 "$WORK/bun-host-x/package/bin/bun" "$DEPS/bun-host/bun"
fi

# 3. Zig 0.15.2 (x86_64 host, 用于交叉编译 opentui)
if [ ! -x "$DEPS/zig/zig" ]; then
  curl -fL --retry 3 -o "$WORK/zig-0.15.2.tar.xz" https://ziglang.org/download/0.15.2/zig-x86_64-linux-0.15.2.tar.xz
  rm -rf "$DEPS/zig"
  mkdir -p "$DEPS/zig"
  tar -xJf "$WORK/zig-0.15.2.tar.xz" -C "$DEPS/zig" --strip-components=1
fi

export WORK DEPS
"$ROOT/scripts/build-opentui.sh"
"$ROOT/scripts/build-fff.sh"
"$ROOT/scripts/build-parcel-watcher.sh"
