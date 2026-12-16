#!/usr/bin/env bash
# 构建 opencode 1.19.6 loong64（GLIBC <= 2.38）并打包
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
WORK=${WORK:-$ROOT/work}
DEPS=${DEPS:-$WORK/deps}
OUT=${OUT:-$WORK/out}
OC_VERSION=${OC_VERSION:-1.19.6}
OC_REPO=${OC_REPO:-https://github.com/anomalyco/opencode}
SRC=${OC_SRC:-$WORK/opencode}

HOST_BUN=${HOST_BUN:-$DEPS/bun-host/bun}
BUN_LOONG64=${BUN_LOONG64:-$DEPS/bun/bun}
QEMU=${QEMU:-qemu-loongarch64}
: "${SYSROOT:?set SYSROOT to a LoongArch64 glibc-2.38 sysroot (passed to qemu -L)}"

for f in "$HOST_BUN" "$BUN_LOONG64"; do
  [ -x "$f" ] || { echo "missing binary: $f (run build-deps.sh)" >&2; exit 1; }
done
for f in \
  "$DEPS/opentui/libopentui.so" \
  "$DEPS/parcel-watcher/watcher.node" \
  "$DEPS/fff/libfff_c.so"; do
  [ -f "$f" ] || { echo "missing native dependency: $f (run build-deps.sh)" >&2; exit 1; }
done

PATCH="$ROOT/patches/opencode-$OC_VERSION-loong64.patch"

# 1. 拉取上游源码并应用补丁
if [ ! -d "$SRC/.git" ]; then
  git clone --depth 1 -b "v$OC_VERSION" "$OC_REPO" "$SRC"
fi
if git -C "$SRC" apply --reverse --check "$PATCH" >/dev/null 2>&1; then
  echo "patch already applied"
else
  git -C "$SRC" apply "$PATCH"
fi

# 2. 安装 JS 依赖（宿主机 bun）；ghostty-web 走 GitHub tarball 兜底
export PATH="$(dirname "$HOST_BUN"):$PATH"
cd "$SRC"
"$HOST_BUN" install --ignore-scripts || echo "bun install returned non-zero, trying ghostty-web fallback" >&2

GW="$SRC/node_modules/.bun/ghostty-web@github+anomalyco+ghostty-web+83c0a07/node_modules/ghostty-web"
if [ ! -f "$GW/package.json" ]; then
  TMP=$(mktemp -d)
  trap 'rm -rf "$TMP"' EXIT
  curl -fL -o "$TMP/ghostty-web.tgz" \
    "https://api.github.com/repos/anomalyco/ghostty-web/tarball/83c0a07b8628b748aed073b232cb4b52a6ca11c1"
  mkdir -p "$TMP/x" "$GW"
  tar -xzmf "$TMP/ghostty-web.tgz" -C "$TMP/x"
  cp -a "$TMP/x"/*/. "$GW"/
  rm -rf "$TMP"
  trap - EXIT
fi
GW_LINK="$SRC/packages/app/node_modules/ghostty-web"
if [ ! -e "$GW_LINK" ]; then
  mkdir -p "$(dirname "$GW_LINK")"
  ln -s "../../../node_modules/.bun/ghostty-web@github+anomalyco+ghostty-web+83c0a07/node_modules/ghostty-web" "$GW_LINK"
fi
[ -f "$SRC/packages/opencode/node_modules/@opentui/core/package.json" ] || { echo "missing @opentui/core after install" >&2; exit 1; }

# 3. 构建 Web UI（宿主机 bun）
(cd "$SRC/packages/app" && OPENCODE_CHANNEL=latest "$HOST_BUN" run build)

# 4. 构建 loong64 二进制（qemu 下 loong64 bun）
MODELS_JSON=${MODELS_DEV_API_JSON:-$WORK/models-api.json}
if [ ! -s "$MODELS_JSON" ]; then
  curl -fL --retry 3 -o "$MODELS_JSON" https://models.dev/api.json
fi

cd "$SRC/packages/opencode"
OPENCODE_VERSION="$OC_VERSION" \
OPENCODE_CHANNEL=latest \
OPENCODE_PREBUILT_WEB_UI=1 \
MODELS_DEV_API_JSON="$MODELS_JSON" \
OPENTUI_LOONG64_LIB="$DEPS/opentui/libopentui.so" \
PARCEL_WATCHER_LOONG64_NODE="$DEPS/parcel-watcher/watcher.node" \
FFF_LOONG64_LIB="$DEPS/fff/libfff_c.so" \
"$QEMU" -L "$SYSROOT" "$BUN_LOONG64" run script/build.ts --single --skip-install --skip-smoke

# 5. 打包
DIST="$SRC/packages/opencode/dist/opencode-linux-loong64"
mkdir -p "$OUT"
chmod -R u+rwX,go+rX "$DIST"
(cd "$DIST/bin" && tar -czf "$OUT/opencode-linux-loong64.tar.gz" *)
(cd "$DIST" && npm pack --pack-destination "$OUT" . >/dev/null)

rm -rf "$SRC/packages/opencode/dist/opencode-ai"
mkdir -p "$SRC/packages/opencode/dist/opencode-ai/bin"
cp "$SRC/packages/opencode/bin/opencode" "$SRC/packages/opencode/dist/opencode-ai/bin/"
cp "$SRC/packages/opencode/script/postinstall.mjs" "$SRC/packages/opencode/dist/opencode-ai/postinstall.mjs"
cp "$SRC/LICENSE" "$SRC/packages/opencode/dist/opencode-ai/LICENSE"
python3 - "$SRC/packages/opencode/dist/opencode-ai/package.json" "$OC_VERSION" <<'PY'
import json, sys
out, version = sys.argv[1], sys.argv[2]
json.dump(
    {
        "name": "opencode-ai",
        "version": version,
        "license": "MIT",
        "bin": {"opencode": "./bin/opencode"},
        "scripts": {"postinstall": "bun ./postinstall.mjs || node ./postinstall.mjs"},
        "optionalDependencies": {
            "opencode-linux-loong64": f"https://github.com/anomalyco/opencode/releases/download/v{version}/opencode-linux-loong64-{version}.tgz"
        },
    },
    open(out, "w"),
    indent=2,
)
PY
(cd "$SRC/packages/opencode/dist/opencode-ai" && npm pack --pack-destination "$OUT" . >/dev/null)

(cd "$OUT" && sha256sum \
  opencode-linux-loong64.tar.gz \
  "opencode-linux-loong64-$OC_VERSION.tgz" \
  "opencode-ai-$OC_VERSION.tgz" > SHA256SUMS)
ls -la "$OUT"
