#!/usr/bin/env bash
# 构建 opencode desktop（Electron）LoongArch64 版本（GLIBC <= 2.38）
#
# 前置条件：
#   1) 已运行 scripts/build-opencode-251.sh 与 bun install，$OC_SRC/packages/cli/dist/cli-linux-loong64/bin
#      中有 wrapper、opencode.bin、sidecar 与运行时库。
#   2) 可用的 loongarch64 交叉 g++（CROSS_CXX）与 glibc 2.38 sysroot（SYSROOT，可选但推荐）。
# 脚本会下载到 $DEPS：Electron 43.7.7 loong64（darkyzhou/electron-loong64）、对应 Node 头文件、
# node-pty 源码与 node-addon-api，然后：
#   - 应用 patches/opencode-$OC_VERSION-desktop-loong64.patch
#   - 交叉编译 node-pty 的 pty.node 并生成 @lydell/node-pty-linux-loong64 平台包
#   - 给 builder-util 的 Arch 枚举补上 loong64（patches/builder-util-26.15.3-loong64.patch）
#   - copy-icons / copy-metainfo / 复制 CLI companions 到 resources/
#   - electron-vite build（宿主机 bun 运行，规避某些文件系统 Node copyfile EPERM）
#   - electron-builder --linux dir:loong64（electron-builder 同样用宿主机 bun 运行）
#   - 调用 package-opencode-desktop.sh 注入启动器并打 tar.gz + deb
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
WORK=${WORK:-$ROOT/work}
DEPS=${DEPS:-$WORK/deps}
OUT=${OUT:-$WORK/out}
OC_VERSION=${OC_VERSION:-2.5.1}
OC_SRC=${OC_SRC:-$WORK/opencode-$OC_VERSION}
SYSROOT=${SYSROOT:-}
CROSS_CXX=${CROSS_CXX:-loongarch64-linux-gnu-g++}

# Electron 44+/官方构建需要 glibc 2.42；43.7.7（darkyzhou/electron-loong64）是满足 glibc <= 2.38 的最新版
ELECTRON_VERSION=${ELECTRON_VERSION:-43.7.7}
ELECTRON_DIST_URL=${ELECTRON_DIST_URL:-https://github.com/darkyzhou/electron-loong64/releases/download/v$ELECTRON_VERSION/electron-v$ELECTRON_VERSION-linux-loong64.zip}
ELECTRON_HEADERS_URL=${ELECTRON_HEADERS_URL:-https://github.com/darkyzhou/electron-loong64/releases/download/v$ELECTRON_VERSION/node-v$ELECTRON_VERSION-headers.tar.gz}
NODE_PTY_VERSION=${NODE_PTY_VERSION:-1.2.0-beta.12}
NODE_ADDON_API_VERSION=${NODE_ADDON_API_VERSION:-7.1.1}
CHANNEL=${OPENCODE_CHANNEL:-prod}

if [ -z "${HOST_BUN:-}" ]; then
  for cand in "$DEPS/bun-host/bun" "$DEPS/bun-host/package/bin/bun"; do
    if [ -x "$cand" ]; then HOST_BUN=$cand; break; fi
  done
fi
HOST_BUN=${HOST_BUN:-}
[ -n "$HOST_BUN" ] && [ -x "$HOST_BUN" ] || { echo "missing host bun (run build-deps-251.sh or set HOST_BUN)" >&2; exit 1; }
command -v "$CROSS_CXX" >/dev/null 2>&1 || [ -x "$CROSS_CXX" ] || { echo "missing cross compiler: $CROSS_CXX" >&2; exit 1; }

CLI_BIN="$OC_SRC/packages/cli/dist/cli-linux-loong64/bin"
[ -f "$CLI_BIN/opencode.bin" ] || { echo "missing built CLI: $CLI_BIN/opencode.bin (run build-opencode-251.sh first)" >&2; exit 1; }
[ -d "$OC_SRC/node_modules" ] || { echo "missing $OC_SRC/node_modules (run bun install in opencode source first)" >&2; exit 1; }

mkdir -p "$WORK" "$DEPS"

# 1. 应用桌面端补丁
PATCH="$ROOT/patches/opencode-$OC_VERSION-desktop-loong64.patch"
if git -C "$OC_SRC" apply --reverse --check "$PATCH" >/dev/null 2>&1; then
  echo "==> desktop patch already applied"
else
  echo "==> applying $PATCH"
  git -C "$OC_SRC" apply "$PATCH"
fi

# 2. Electron 43.7.7 loong64 运行时与 Node 头文件
ELECTRON_DIR="$DEPS/electron-$ELECTRON_VERSION"
if [ ! -x "$ELECTRON_DIR/electron" ] || [ ! -f "$ELECTRON_DIR/version" ]; then
  echo "==> downloading Electron $ELECTRON_VERSION (loong64)"
  curl -fL --retry 3 -o "$WORK/electron-$ELECTRON_VERSION.zip" "$ELECTRON_DIST_URL"
  rm -rf "$ELECTRON_DIR"
  mkdir -p "$ELECTRON_DIR"
  if command -v unzip >/dev/null 2>&1; then
    unzip -q "$WORK/electron-$ELECTRON_VERSION.zip" -d "$ELECTRON_DIR"
  else
    python3 -m zipfile -e "$WORK/electron-$ELECTRON_VERSION.zip" "$ELECTRON_DIR"
  fi
fi
chmod 755 "$ELECTRON_DIR/electron" "$ELECTRON_DIR/chrome-sandbox" "$ELECTRON_DIR/chrome_crashpad_handler" 2>/dev/null || true

HEADERS_DIR="$DEPS/electron-$ELECTRON_VERSION-headers"
if [ ! -f "$HEADERS_DIR/node_headers/include/node/node_api.h" ]; then
  echo "==> downloading Electron $ELECTRON_VERSION headers"
  curl -fL --retry 3 -o "$WORK/electron-$ELECTRON_VERSION-headers.tar.gz" "$ELECTRON_HEADERS_URL"
  rm -rf "$HEADERS_DIR"
  mkdir -p "$HEADERS_DIR"
  tar -xzf "$WORK/electron-$ELECTRON_VERSION-headers.tar.gz" -C "$HEADERS_DIR"
fi

# 3. node-pty 源码与 node-addon-api
PTY_SRC="$DEPS/node-pty-src"
if [ ! -f "$PTY_SRC/src/unix/pty.cc" ]; then
  echo "==> downloading node-pty $NODE_PTY_VERSION source"
  curl -fL --retry 3 -o "$WORK/node-pty-$NODE_PTY_VERSION.tgz" \
    "https://registry.npmjs.org/node-pty/-/node-pty-$NODE_PTY_VERSION.tgz"
  rm -rf "$PTY_SRC"
  mkdir -p "$PTY_SRC"
  tar -xzf "$WORK/node-pty-$NODE_PTY_VERSION.tgz" -C "$PTY_SRC" --strip-components=1
fi
ADDON_API="$DEPS/node-addon-api"
if [ ! -f "$ADDON_API/package/napi.h" ]; then
  echo "==> downloading node-addon-api $NODE_ADDON_API_VERSION"
  curl -fL --retry 3 -o "$WORK/node-addon-api-$NODE_ADDON_API_VERSION.tgz" \
    "https://registry.npmjs.org/node-addon-api/-/node-addon-api-$NODE_ADDON_API_VERSION.tgz"
  rm -rf "$ADDON_API"
  mkdir -p "$ADDON_API"
  tar -xzf "$WORK/node-addon-api-$NODE_ADDON_API_VERSION.tgz" -C "$ADDON_API"
fi

# 4. 交叉编译 pty.node（N-API addon，不链接 libstdc++/libgcc，GLIBC <= 2.38）
PTY_BUILD="$DEPS/node-pty-build"
mkdir -p "$PTY_BUILD"
echo "==> compiling pty.node"
EXTRA_LDFLAGS=()
if [ -n "$SYSROOT" ]; then
  EXTRA_LDFLAGS+=("-L$SYSROOT/usr/lib" "-Wl,-rpath-link,$SYSROOT/usr/lib")
fi
"$CROSS_CXX" "${EXTRA_LDFLAGS[@]}" \
  -shared -fPIC -O2 -fstack-protector-strong -Wall -std=c++17 \
  -DNAPI_VERSION=8 -DNAPI_CPP_EXCEPTIONS \
  -I"$HEADERS_DIR/node_headers/include/node" \
  -I"$ADDON_API/package" \
  "$PTY_SRC/src/unix/pty.cc" \
  -lutil -pthread -static-libstdc++ -static-libgcc \
  -o "$PTY_BUILD/pty.node"

# 5. 生成 @lydell/node-pty-linux-loong64 平台包（lib/ 复用 linux-x64 平台包，pty.node 用交叉产物）
DESKTOP_DIR="$OC_SRC/packages/desktop"
PTY_PKG="$DESKTOP_DIR/node_modules/@lydell/node-pty-linux-loong64"
X64_PKG="$DESKTOP_DIR/node_modules/@lydell/node-pty-linux-x64"
if [ ! -d "$X64_PKG/lib" ]; then
  echo "==> downloading @lydell/node-pty-linux-x64 (for platform JS files)"
  curl -fL --retry 3 -o "$WORK/node-pty-linux-x64.tgz" \
    "https://registry.npmjs.org/@lydell/node-pty-linux-x64/-/node-pty-linux-x64-$NODE_PTY_VERSION.tgz"
  rm -rf "$X64_PKG"
  mkdir -p "$X64_PKG"
  tar -xzf "$WORK/node-pty-linux-x64.tgz" -C "$X64_PKG" --strip-components=1
fi
rm -rf "$PTY_PKG"
mkdir -p "$PTY_PKG/prebuilds/linux-loong64"
cp -r "$X64_PKG/lib" "$PTY_PKG/lib"
[ -f "$X64_PKG/LICENSE" ] && cp "$X64_PKG/LICENSE" "$PTY_PKG/LICENSE"
install -m755 "$PTY_BUILD/pty.node" "$PTY_PKG/prebuilds/linux-loong64/pty.node"
cat > "$PTY_PKG/package.json" <<EOF
{
  "name": "@lydell/node-pty-linux-loong64",
  "version": "$NODE_PTY_VERSION",
  "description": "The node-pty package, stripped down only for linux-loong64.",
  "repository": {
    "type": "git",
    "url": "git://github.com/lydell/node-pty.git"
  },
  "license": "MIT",
  "type": "commonjs",
  "exports": "./lib/index.js",
  "os": ["linux"],
  "cpu": ["loong64"]
}
EOF

# 6. 给 electron-builder 的 builder-util 增加 loong64 架构
echo "==> patching builder-util (loong64 Arch)"
patched=0
for d in "$OC_SRC"/node_modules/.bun/builder-util@*/node_modules/builder-util; do
  [ -f "$d/out/arch.js" ] || continue
  patched=1
  if ! grep -q 'loong64' "$d/out/arch.js"; then
    patch -d "$d" -p1 < "$ROOT/patches/builder-util-26.15.3-loong64.patch"
  fi
done
[ "$patched" = 1 ] || { echo "builder-util not found under $OC_SRC/node_modules/.bun (bun install first)" >&2; exit 1; }

# 7. 准备 desktop 资源并用宿主机 bun 运行 electron-vite / electron-builder
cd "$DESKTOP_DIR"
export PATH="$(dirname "$HOST_BUN"):$PATH"
export OPENCODE_CHANNEL="$CHANNEL"
export OPENCODE_VERSION="$OC_VERSION"
export OPENCODE_TARGET="linux-loong64"
export ELECTRON_SKIP_BINARY_DOWNLOAD=1

echo "==> copying desktop resources (icons, metainfo, bundled CLI)"
"$HOST_BUN" ./script/copy-icons.ts "$CHANNEL"
"$HOST_BUN" ./script/copy-metainfo.ts "$CHANNEL"
"$HOST_BUN" -e "import { copyBuiltCliToResources } from '$DESKTOP_DIR/script/utils.ts'; await copyBuiltCliToResources('$OC_SRC/packages/cli/dist')"

echo "==> electron-vite build"
"$HOST_BUN" ./node_modules/electron-vite/bin/electron-vite.js build
"$HOST_BUN" -e "import { verifyBundles } from '$DESKTOP_DIR/script/verify-bundles.ts'; await verifyBundles('$DESKTOP_DIR/out')"

echo "==> electron-builder --linux dir:loong64"
rm -rf dist
"$HOST_BUN" ./node_modules/electron-builder/out/cli/cli.js --linux dir:loong64 \
  --config electron-builder.config.ts --publish never \
  -c.electronDist="$ELECTRON_DIR" -c.electronVersion="$ELECTRON_VERSION"

# 8. 启动器注入 + tar.gz + deb
if [ "${SKIP_PACKAGE:-0}" != 1 ]; then
  OC_VERSION="$OC_VERSION" OC_SRC="$OC_SRC" WORK="$WORK" OUT="$OUT" \
    "$ROOT/scripts/package-opencode-desktop.sh" "$DESKTOP_DIR/dist/linux-loong64-unpacked"
fi
