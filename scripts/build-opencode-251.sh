#!/usr/bin/env bash
# 构建 opencode 2.5.1 loong64（GLIBC <= 2.38）并打包
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
WORK=${WORK:-$ROOT/work}
DEPS=${DEPS:-$WORK/deps}
OUT=${OUT:-$WORK/out}
OC_VERSION=${OC_VERSION:-2.5.1}
OC_REPO=${OC_REPO:-https://github.com/anomalyco/opencode}
SRC=${OC_SRC:-$WORK/opencode-2.5.1}

HOST_BUN=${HOST_BUN:-$DEPS/bun-host/bun}
BUN_LOONG64=${BUN_LOONG64:-$DEPS/bun/bun}
QEMU=${QEMU:-qemu-loongarch64}
: "${SYSROOT:?set SYSROOT to a LoongArch64 glibc-2.38 sysroot (passed to qemu -L)}"

for f in "$HOST_BUN" "$BUN_LOONG64"; do
  [ -x "$f" ] || { echo "missing binary: $f (run build-deps-251.sh)" >&2; exit 1; }
done
for f in \
  "$DEPS/opentui-0.9.13/libopentui.so" \
  "$DEPS/parcel-watcher/watcher.node" \
  "$DEPS/fff/libfff_c.so" \
  "$DEPS/bun-pty/librust_pty.so" \
  "$DEPS/ripgrep/rg"; do
  [ -f "$f" ] || { echo "missing native dependency: $f (run build-deps-251.sh)" >&2; exit 1; }
done

PATCH="$ROOT/patches/opencode-$OC_VERSION-loong64.patch"

# 1. 拉取源码并应用补丁
if [ ! -d "$SRC/.git" ]; then
  git clone --depth 1 -b "v$OC_VERSION" "$OC_REPO" "$SRC"
fi
if git -C "$SRC" apply --reverse --check "$PATCH" >/dev/null 2>&1; then
  echo "patch already applied"
else
  git -C "$SRC" apply "$PATCH"
fi

# 2. process-daemon / opencode-pty（需要已打补丁的 build.rs）
OC_SRC="$SRC" "$ROOT/scripts/build-opencode-pty.sh"

# 3. 安装 JS 依赖（宿主机 bun）；ghostty-web 走 GitHub tarball 兜底
export PATH="$(dirname "$HOST_BUN"):$PATH"
cd "$SRC"
"$HOST_BUN" install --ignore-scripts || echo "bun install returned non-zero, trying ghostty-web fallback" >&2

GW="$SRC/node_modules/.bun/ghostty-web@github+anomalyco+ghostty-web+e91e38a/node_modules/ghostty-web"
if [ ! -f "$GW/package.json" ]; then
  TMP=$(mktemp -d)
  trap 'rm -rf "$TMP"' EXIT
  curl -fL -o "$TMP/ghostty-web.tgz" \
    "https://api.github.com/repos/anomalyco/ghostty-web/tarball/e91e38a9ceb13c566ddfa15185a9393849f712a9"
  mkdir -p "$TMP/x" "$GW"
  tar -xzmf "$TMP/ghostty-web.tgz" -C "$TMP/x"
  cp -a "$TMP/x"/*/. "$GW"/
  rm -rf "$TMP"
  trap - EXIT
fi
GW_LINK="$SRC/packages/app/node_modules/ghostty-web"
if [ ! -e "$GW_LINK" ]; then
  mkdir -p "$(dirname "$GW_LINK")"
  ln -s "../../../node_modules/.bun/ghostty-web@github+anomalyco+ghostty-web+e91e38a/node_modules/ghostty-web" "$GW_LINK"
fi
[ -f "$SRC/packages/cli/node_modules/@opentui/core/package.json" ] || { echo "missing @opentui/core after install" >&2; exit 1; }

# 4. 构建 Web UI（宿主机 bun）
(cd "$SRC/packages/app" && \
  OPENCODE_CHANNEL=latest VITE_OPENCODE_SERVER_MODE=origin VITE_OPENCODE_VERSION="$OC_VERSION" \
  "$HOST_BUN" run build)

# 5. 构建 loong64 二进制（qemu 下 loong64 bun）
cd "$SRC/packages/cli"
OPENCODE_VERSION="$OC_VERSION" \
OPENCODE_CHANNEL=latest \
OPENCODE_PREBUILT_WEB_UI=1 \
OPENTUI_LOONG64_LIB="$DEPS/opentui-0.9.13/libopentui.so" \
PARCEL_WATCHER_LOONG64_NODE="$DEPS/parcel-watcher/watcher.node" \
FFF_LOONG64_LIB="$DEPS/fff/libfff_c.so" \
BUN_PTY_LOONG64_LIB="$DEPS/bun-pty/librust_pty.so" \
OPENCODE_RG_BIN="$DEPS/ripgrep/rg" \
OPENCODE_PTY_BIN="$DEPS/opencode-pty/opencode-pty" \
"$QEMU" -L "$SYSROOT" "$BUN_LOONG64" run script/build.ts --single --skip-install --skip-web-ui

# 6. 打入运行时库、wrapper 并打包
DIST="$SRC/packages/cli/dist/cli-linux-loong64"
PKG_OUT="$OUT/opencode-$OC_VERSION"
mkdir -p "$PKG_OUT"
# Bun 1.4.0 链接 ICU 78 / 较新的 libstdc++，Deepin 25 等 loong64 发行版自带的版本不够新，
# 将 sysroot 中的运行时库随包附带，由 wrapper 通过 LD_LIBRARY_PATH 加载。
for lib in libicui18n.so.78 libicuuc.so.78 libicudata.so.78 libstdc++.so.6 libgcc_s.so.1; do
  src="$SYSROOT/usr/lib/$lib"
  [ -e "$src" ] || { echo "missing runtime library in sysroot: $src" >&2; exit 1; }
  cp -Lf "$src" "$DIST/bin/$lib"
  chmod 755 "$DIST/bin/$lib"
done
mv -f "$DIST/bin/opencode" "$DIST/bin/opencode.bin"
install -m755 "$ROOT/scripts/opencode-wrapper.sh" "$DIST/bin/opencode"
chmod -R u+rwX,go+rX "$DIST"
(cd "$DIST/bin" && tar -czf "$PKG_OUT/opencode-linux-loong64.tar.gz" *)
(cd "$DIST" && npm pack --pack-destination "$PKG_OUT" >/dev/null)

# 6b. @opencode/cli 主包（loong64；postinstall 复制二进制与全部 sidecar）
STAGE="$PKG_OUT/stage/package"
rm -rf "$PKG_OUT/stage"
mkdir -p "$STAGE/bin"
cp "$SRC/LICENSE" "$STAGE/LICENSE"
cat > "$STAGE/package.json" <<EOF
{
  "name": "@opencode/cli",
  "version": "$OC_VERSION",
  "license": "MIT",
  "repository": { "type": "git", "url": "git+https://github.com/anomalyco/opencode.git" },
  "bin": { "opencode": "./bin/opencode", "opencode2": "./bin/opencode" },
  "scripts": { "postinstall": "node ./postinstall.mjs" },
  "os": ["linux"],
  "cpu": ["loong64"],
  "optionalDependencies": { "@opencode/cli-linux-loong64": "$OC_VERSION" }
}
EOF
printf '#!/bin/sh\necho "OpenCode postinstall was not run" >&2\nexit 1\n' > "$STAGE/bin/opencode"
chmod +x "$STAGE/bin/opencode"
cat > "$STAGE/postinstall.mjs" <<'EOF'
#!/usr/bin/env node
import fs from "node:fs"
import path from "node:path"
import { createRequire } from "node:module"
import { fileURLToPath } from "node:url"

const directory = path.dirname(fileURLToPath(import.meta.url))
const require = createRequire(import.meta.url)
const platform = "@opencode/cli-linux-loong64"
const packageJson = JSON.parse(fs.readFileSync(path.join(directory, "package.json"), "utf8"))
const version = packageJson.optionalDependencies?.[platform]
const packagePath = require.resolve(`${platform}/package.json`)
const installed = JSON.parse(fs.readFileSync(packagePath, "utf8"))
if (installed.version !== version) throw new Error(`${platform} is ${installed.version}, expected ${version}`)
const sourceDir = path.join(path.dirname(packagePath), "bin")
const targetDir = path.join(directory, "bin")
fs.mkdirSync(targetDir, { recursive: true })
for (const name of fs.readdirSync(sourceDir)) {
  const source = path.join(sourceDir, name)
  if (!fs.statSync(source).isFile()) continue
  const target = path.join(targetDir, name)
  fs.copyFileSync(source, target)
  fs.chmodSync(target, 0o755)
}
console.log(`OpenCode ${packageJson.version} installed for linux-loong64`)
EOF
(cd "$STAGE" && npm pack --pack-destination "$PKG_OUT" >/dev/null)
rm -rf "$PKG_OUT/stage"

# 6c. CLI deb（/opt/opencode + /usr/bin/opencode）；并刷新 SHA256SUMS
OC_VERSION="$OC_VERSION" OC_SRC="$OC_SRC" WORK="$WORK" OUT="$OUT" PKG_OUT="$PKG_OUT" \
  DEB_REVISION="${DEB_REVISION:-1}" \
  "$ROOT/scripts/make-opencode-cli-deb.sh"
ls -la "$PKG_OUT"
