#!/usr/bin/env bash
# 构建 cli-rs（opencode-native）loong64（GLIBC <= 2.38），并打包自带 opencode 2.5.1 服务端
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
WORK=${WORK:-$ROOT/work}
DEPS=${DEPS:-$WORK/deps}
OUT=${OUT:-$WORK/out}
OC_VERSION=${OC_VERSION:-2.5.1}
CLI_RS_TAG=${CLI_RS_TAG:-cli-rs-v0.1.0-preview.6}
CLI_RS_VERSION=${CLI_RS_VERSION:-${CLI_RS_TAG#cli-rs-v}}
CLI_RS_REPO=${CLI_RS_REPO:-https://github.com/anomalyco/opencode}
SRC=${CLI_RS_SRC:-$WORK/cli-rs-$CLI_RS_VERSION}
TARGET_DIR=${CLI_RS_TARGET_DIR:-$WORK/cli-rs-target}
CRATES=${CLI_RS_CRATES:-$WORK/crates}

CROSS_CC=${CROSS_CC:-loongarch64-linux-gnu-gcc}
CROSS_CXX=${CROSS_CXX:-loongarch64-linux-gnu-g++}
CROSS_AR=${CROSS_AR:-loongarch64-linux-gnu-ar}

: "${SYSROOT:=}"
[ -f "$DEPS/opentui-0.9.15/libopentui.a" ] || { echo "missing $DEPS/opentui-0.9.15/libopentui.a (run build-deps-251.sh)" >&2; exit 1; }
[ -f "$DEPS/opentui-0.9.15/opentui.h" ] || { echo "missing $DEPS/opentui-0.9.15/opentui.h (run build-deps-251.sh)" >&2; exit 1; }

# 1. 上游源码
if [ ! -f "$SRC/packages/cli-rs/Cargo.toml" ]; then
  git clone --depth 1 -b "$CLI_RS_TAG" "$CLI_RS_REPO" "$SRC"
fi

# 2. opentui-sys 0.9.15 增加 loongarch64 目标（从 crates.io 取原始 crate 并打补丁）
mkdir -p "$CRATES"
if [ ! -f "$CRATES/opentui-sys/Cargo.toml" ]; then
  mkdir -p "$CRATES/opentui-sys"
  curl -fL --retry 3 -o "$WORK/opentui-sys-0.9.15.crate" https://static.crates.io/crates/opentui-sys/opentui-sys-0.9.15.crate
  tar -xzf "$WORK/opentui-sys-0.9.15.crate" -C "$CRATES/opentui-sys" --strip-components=1
fi
if ! grep -q 'loongarch64-unknown-linux-gnu' "$CRATES/opentui-sys/build.rs"; then
  patch -d "$CRATES/opentui-sys" -p1 < "$ROOT/patches/opentui-sys-0.9.15-loongarch64.patch"
fi

# 3. 交叉编译
cd "$SRC/packages/cli-rs"
rustup target add loongarch64-unknown-linux-gnu >/dev/null 2>&1 || true

export CARGO_TARGET_DIR="$TARGET_DIR"
export CARGO_TARGET_LOONGARCH64_UNKNOWN_LINUX_GNU_LINKER="$CROSS_CC"
export CC_loongarch64_unknown_linux_gnu="$CROSS_CC"
export CXX_loongarch64_unknown_linux_gnu="$CROSS_CXX"
export AR_loongarch64_unknown_linux_gnu="$CROSS_AR"
export RANLIB_loongarch64_unknown_linux_gnu="${RANLIB_loongarch64_unknown_linux_gnu:-loongarch64-linux-gnu-ranlib}"
export OPENTUI_LIB_DIR="$DEPS/opentui-0.9.15"
export OPENCODE_VERSION="$CLI_RS_VERSION"
export OPENCODE_SERVER_VERSION="$OC_VERSION"
export OPENCODE_NATIVE_COMMIT="${OPENCODE_NATIVE_COMMIT:-$(git -C "$SRC" rev-parse --short HEAD)}"
export CARGO_PROFILE_DIST_STRIP=symbols

cargo build --profile dist --bin opencode-native --target loongarch64-unknown-linux-gnu \
  --config "patch.crates-io.opentui-sys.path=\"$CRATES/opentui-sys\""

BIN="$TARGET_DIR/loongarch64-unknown-linux-gnu/dist/opencode-native"
[ -x "$BIN" ] || { echo "opencode-native not found: $BIN" >&2; exit 1; }

# 4. 打包（opencode-native + 内置的 opencode 2.5.1 服务端及其 sidecar + opencode.version）
OC_DIST="$WORK/opencode-$OC_VERSION/packages/cli/dist/cli-linux-loong64/bin"
[ -x "$OC_DIST/opencode" ] || { echo "missing opencode $OC_VERSION build: $OC_DIST (run build-opencode-251.sh)" >&2; exit 1; }

NAME="opencode-native-$CLI_RS_VERSION-loongarch64-unknown-linux-gnu"
PKG="$OUT/cli-rs/$NAME"
rm -rf "$PKG"
mkdir -p "$PKG"
install -m755 "$BIN" "$PKG/opencode-native"
# 带上 opencode 服务端（opencode.bin + wrapper）、全部 sidecar 与运行时库
for f in "$OC_DIST"/*; do
  [ -f "$f" ] || continue
  install -m755 "$f" "$PKG/$(basename "$f")"
done
printf '%s\n' "$OC_VERSION" > "$PKG/opencode.version"
cp "$SRC/LICENSE" "$PKG/LICENSE" 2>/dev/null || true

mkdir -p "$OUT/cli-rs"
tar -C "$OUT/cli-rs" -czf "$OUT/cli-rs/$NAME.tar.gz" "$NAME"
# 5. deb（/opt/opencode-native + /usr/bin/opencode-native）；并刷新 SHA256SUMS
CLI_RS_VERSION="$CLI_RS_VERSION" WORK="$WORK" OUT="$OUT" PKG_OUT="$OUT/cli-rs" \
  DEB_REVISION="${DEB_REVISION:-1}" \
  "$ROOT/scripts/make-opencode-native-deb.sh"
ls -la "$OUT/cli-rs"
