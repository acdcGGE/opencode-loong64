#!/usr/bin/env bash
# 把 cli-rs（opencode-native 及内置 opencode 2.5.1 服务端）打成 loong64 .deb
# 安装到 /opt/opencode-native，提供 /usr/bin/opencode-native 链接。
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
WORK=${WORK:-$ROOT/work}
OUT=${OUT:-$WORK/out}
CLI_RS_VERSION=${CLI_RS_VERSION:-0.1.0-preview.6}
PKG_NAME="opencode-native-$CLI_RS_VERSION-loongarch64-unknown-linux-gnu"
PKG_DIR=${PKG_DIR:-$OUT/cli-rs/$PKG_NAME}
PKG_OUT=${PKG_OUT:-$OUT/cli-rs}

ARCH=loong64
PREFIX=/opt/opencode-native
DEB_REVISION=${DEB_REVISION:-1}
DEB_VER="${CLI_RS_VERSION}-${DEB_REVISION}"
DEB_NAME="opencode-native_${DEB_VER}_${ARCH}.deb"
DEB_DEPENDS=${DEB_DEPENDS:-"libc6"}
DEB_RECOMMENDS=${DEB_RECOMMENDS:-"ca-certificates, xdg-utils"}

. "$ROOT/scripts/lib-deb.sh"

[ -x "$PKG_DIR/opencode-native" ] || { echo "missing cli-rs package: $PKG_DIR/opencode-native (run build-cli-rs.sh first)" >&2; exit 1; }
# Debian 版本号允许上游版本含 '-'（如 0.1.0-preview.6），末尾追加 revision
mkdir -p "$PKG_OUT"

DEB_ROOT="$WORK/native-deb"
rm -rf "$DEB_ROOT"
APPDIR="$DEB_ROOT$PREFIX"
mkdir -p "$APPDIR" "$DEB_ROOT/DEBIAN" "$DEB_ROOT/usr/bin"

for f in "$PKG_DIR"/*; do
  [ -f "$f" ] || continue
  install -m755 "$f" "$APPDIR/$(basename "$f")"
done
chmod 644 "$APPDIR/opencode.version" "$APPDIR/LICENSE" 2>/dev/null || true
ln -sf "$PREFIX/opencode-native" "$DEB_ROOT/usr/bin/opencode-native"

cat > "$DEB_ROOT/DEBIAN/control" <<EOF
Package: opencode-native
Version: $DEB_VER
Section: devel
Priority: optional
Architecture: $ARCH
Maintainer: opencode-loong64 <noreply@localhost>
Homepage: https://opencode.ai
Installed-Size: $(du -sk "$APPDIR" | cut -f1)
Depends: $DEB_DEPENDS
Recommends: $DEB_RECOMMENDS
Description: OpenCode Rust TUI client with bundled server (LoongArch64)
 Open source AI coding agent native Rust TUI (opencode-native
 $CLI_RS_VERSION) for LoongArch64 (loong64), bundled with the opencode
 server binary, native sidecars and runtime libraries.
EOF
chmod 755 "$DEB_ROOT" "$DEB_ROOT/usr" "$DEB_ROOT/usr/bin" "$DEB_ROOT$PREFIX"

echo "==> 打包 deb: $DEB_NAME"
build_deb "$DEB_ROOT" "$PKG_OUT/$DEB_NAME" "$WORK"

names=("$PKG_NAME.tar.gz" "$DEB_NAME")
existing=()
for n in "${names[@]}"; do
  [ -f "$PKG_OUT/$n" ] && existing+=("$n")
done
( cd "$PKG_OUT" && sha256sum "${existing[@]}" > SHA256SUMS )

echo
ls -lh "$PKG_OUT/$DEB_NAME"
echo "==> 完成: $PKG_OUT/$DEB_NAME"
