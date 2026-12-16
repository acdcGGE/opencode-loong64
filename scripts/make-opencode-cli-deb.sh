#!/usr/bin/env bash
# 把 opencode 2.5.1 CLI（wrapper + opencode.bin + sidecar + 运行时库）打成 loong64 .deb
# 安装到 /opt/opencode，提供 /usr/bin/opencode 链接。
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
WORK=${WORK:-$ROOT/work}
OUT=${OUT:-$WORK/out}
OC_VERSION=${OC_VERSION:-2.5.1}
OC_SRC=${OC_SRC:-$WORK/opencode-$OC_VERSION}
DIST=${DIST:-$OC_SRC/packages/cli/dist/cli-linux-loong64/bin}
PKG_OUT=${PKG_OUT:-$OUT/opencode-$OC_VERSION}

ARCH=loong64
PREFIX=/opt/opencode
DEB_REVISION=${DEB_REVISION:-1}
DEB_VER="${OC_VERSION}-${DEB_REVISION}"
DEB_NAME="opencode_${DEB_VER}_${ARCH}.deb"
DEB_DEPENDS=${DEB_DEPENDS:-"libc6"}
DEB_RECOMMENDS=${DEB_RECOMMENDS:-"ca-certificates, xdg-utils"}

. "$ROOT/scripts/lib-deb.sh"

[ -x "$DIST/opencode" ] || { echo "missing opencode CLI build: $DIST/opencode (run build-opencode-251.sh first)" >&2; exit 1; }
[ -f "$DIST/opencode.bin" ] || { echo "missing $DIST/opencode.bin" >&2; exit 1; }
mkdir -p "$PKG_OUT"

DEB_ROOT="$WORK/cli-deb"
rm -rf "$DEB_ROOT"
APPDIR="$DEB_ROOT$PREFIX"
mkdir -p "$APPDIR" "$DEB_ROOT/DEBIAN" "$DEB_ROOT/usr/bin"

for f in "$DIST"/*; do
  [ -f "$f" ] || continue
  install -m755 "$f" "$APPDIR/$(basename "$f")"
done
ln -sf "$PREFIX/opencode" "$DEB_ROOT/usr/bin/opencode"

cat > "$DEB_ROOT/DEBIAN/control" <<EOF
Package: opencode
Version: $DEB_VER
Section: devel
Priority: optional
Architecture: $ARCH
Maintainer: opencode-loong64 <noreply@localhost>
Homepage: https://opencode.ai
Installed-Size: $(du -sk "$APPDIR" | cut -f1)
Depends: $DEB_DEPENDS
Recommends: $DEB_RECOMMENDS
Description: OpenCode CLI and web UI server (LoongArch64)
 Open source AI coding agent for LoongArch64 (loong64). Includes the
 bundled opencode $OC_VERSION binary, native sidecars and runtime libraries.
 It provides the terminal TUI as well as the local API / web UI server
 (opencode serve).
EOF
chmod 755 "$DEB_ROOT" "$DEB_ROOT/usr" "$DEB_ROOT/usr/bin" "$DEB_ROOT$PREFIX"

echo "==> 打包 deb: $DEB_NAME"
build_deb "$DEB_ROOT" "$PKG_OUT/$DEB_NAME" "$WORK"

# 刷新产物目录的 SHA256SUMS（只列实际存在的文件）
names=(
  "opencode-linux-loong64.tar.gz"
  "opencode-cli-linux-loong64-$OC_VERSION.tgz"
  "opencode-cli-$OC_VERSION.tgz"
  "$DEB_NAME"
)
existing=()
for n in "${names[@]}"; do
  [ -f "$PKG_OUT/$n" ] && existing+=("$n")
done
( cd "$PKG_OUT" && sha256sum "${existing[@]}" > SHA256SUMS )

echo
ls -lh "$PKG_OUT/$DEB_NAME"
echo "==> 完成: $PKG_OUT/$DEB_NAME"
