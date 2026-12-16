#!/usr/bin/env bash
# 准备 opencode 2.5.1 + cli-rs 所需的全部 loong64 原生依赖到 work/deps
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
WORK=${WORK:-$ROOT/work}
DEPS=${DEPS:-$WORK/deps}
mkdir -p "$WORK" "$DEPS"

# 1. bun 1.4.0 (loong64) 与宿主机 bun（web UI / bun install）
if [ ! -x "$DEPS/bun/bun" ]; then
  "$ROOT/scripts/fetch-bun.sh" "$DEPS/bun"
fi
if [ ! -x "$DEPS/bun-host/bun" ]; then
  curl -fL --retry 3 -o "$WORK/bun-host.tgz" https://registry.npmjs.org/@oven/bun-linux-x64/-/bun-linux-x64-1.4.5.tgz
  rm -rf "$WORK/bun-host-x"
  mkdir -p "$WORK/bun-host-x"
  tar -xzmf "$WORK/bun-host.tgz" -C "$WORK/bun-host-x"
  mkdir -p "$DEPS/bun-host"
  install -m755 "$WORK/bun-host-x/package/bin/bun" "$DEPS/bun-host/bun"
fi

# 2. OpenTUI 0.9.13（opencode 2.5.1 动态库）与 0.9.15（cli-rs 静态库 + 头文件）
"$ROOT/scripts/build-opentui-zig.sh" 0.9.13
"$ROOT/scripts/build-opentui-zig.sh" 0.9.15

# 3. ripgrep 16.0.0（内嵌到 opencode 2.5.1）
"$ROOT/scripts/build-ripgrep.sh"

# 4. bun-pty rust-pty（librust_pty.so）
"$ROOT/scripts/build-bun-pty-rust.sh"

# 5. fff libfff_c.so 与 parcel-watcher watcher.node（与 1.19.6 共用）
"$ROOT/scripts/build-fff.sh"
"$ROOT/scripts/build-parcel-watcher.sh"

# 6. process-daemon（opencode-pty）在 build-opencode-251.sh 里，依赖已打补丁的 opencode 源码
echo "deps ready under $DEPS"
