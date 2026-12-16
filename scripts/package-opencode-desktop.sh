#!/usr/bin/env bash
# 把 opencode desktop 的 linux-loong64-unpacked 产物注入启动器并打包成 tar.gz + deb
# 用法: package-opencode-desktop.sh [unpacked目录]
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
WORK=${WORK:-$ROOT/work}
OUT=${OUT:-$WORK/out}
OC_VERSION=${OC_VERSION:-2.5.1}
OC_SRC=${OC_SRC:-$WORK/opencode-$OC_VERSION}
UNPACKED=${1:-$OC_SRC/packages/desktop/dist/linux-loong64-unpacked}
PKG_OUT="$OUT/opencode-desktop-$OC_VERSION"
LAUNCHER=${LAUNCHER:-$ROOT/scripts/opencode-desktop-launcher.sh}

APP_ID=ai.opencode.desktop
PREFIX=/opt/opencode-desktop
ARCH=loong64
DEB_REVISION=${DEB_REVISION:-1}
DEB_VER="${OC_VERSION}-${DEB_REVISION}"
DEB_NAME="opencode-desktop_${DEB_VER}_${ARCH}.deb"
TAR_NAME="opencode-desktop-${OC_VERSION}-linux-${ARCH}.tar.gz"
# Electron/Chromium 运行时依赖（Deepin 25 实机确认包名存在）；可用 DEB_DEPENDS="" 清空
DEB_DEPENDS=${DEB_DEPENDS:-"libc6, libgtk-3-0, libnotify4, libnss3, libxss1, libxtst6, xdg-utils, libatspi2.0-0, libdrm2, libgbm1, libasound2, libcups2, libxkbcommon0, libpango-1.0-0, libcairo2, libsecret-1-0"}

[ -d "$UNPACKED" ] || { echo "missing unpacked dir: $UNPACKED" >&2; exit 1; }
[ -f "$UNPACKED/resources/app.asar" ] || { echo "not an electron-builder unpacked dir: $UNPACKED" >&2; exit 1; }
[ -f "$LAUNCHER" ] || { echo "missing launcher: $LAUNCHER" >&2; exit 1; }

mkdir -p "$PKG_OUT"

# ---------------------------------------------------------------- 目录树（tar.gz）
STAGE_ROOT="$WORK/desktop-stage"
STAGE="$STAGE_ROOT/opencode-desktop-$OC_VERSION-linux-$ARCH"
rm -rf "$STAGE"
mkdir -p "$STAGE"
# 不用 cp -a：部分文件系统（如本环境）不允许 utime，复制时间戳会报 EPERM
cp -r "$UNPACKED/." "$STAGE/"

# 参考 dsh_desktop-loong64：把 Electron 可执行文件改名为 .bin，由启动器接管入口
# （清除 ELECTRON_RUN_AS_NODE、默认 X11 Ozone、支持通过 /usr/bin 符号链接启动）。
mv -f "$STAGE/opencode-desktop" "$STAGE/opencode-desktop.bin"
install -m755 "$LAUNCHER" "$STAGE/opencode-desktop"
chmod 755 "$STAGE/opencode-desktop.bin" "$STAGE/chrome-sandbox" "$STAGE/chrome_crashpad_handler" 2>/dev/null || true
chmod -R u+rwX,go+rX "$STAGE"

echo "==> 打包 tar.gz: $TAR_NAME"
tar -czf "$PKG_OUT/$TAR_NAME" -C "$STAGE_ROOT" "opencode-desktop-$OC_VERSION-linux-$ARCH"

# ---------------------------------------------------------------- deb 组装
DEB_ROOT="$WORK/desktop-deb"
rm -rf "$DEB_ROOT"
APPDIR="$DEB_ROOT$PREFIX"
mkdir -p "$APPDIR"
cp -r "$STAGE/." "$APPDIR/"
# chrome-sandbox 使用 setuid root（dpkg 解包时按包内权限设置）
chmod 4755 "$APPDIR/chrome-sandbox" 2>/dev/null || true

mkdir -p "$DEB_ROOT/DEBIAN" \
  "$DEB_ROOT/usr/bin" \
  "$DEB_ROOT/usr/share/applications" \
  "$DEB_ROOT/usr/share/metainfo"

METAINFO="$OC_SRC/packages/desktop/resources/$APP_ID.metainfo.xml"
if [ -f "$METAINFO" ]; then
  install -m644 "$METAINFO" "$DEB_ROOT/usr/share/metainfo/$APP_ID.metainfo.xml"
fi

cat > "$DEB_ROOT/usr/share/applications/$APP_ID.desktop" <<EOF
[Desktop Entry]
Name=OpenCode
Comment=Open source AI coding agent
Exec=$PREFIX/opencode-desktop %U
Terminal=false
Type=Application
Icon=$APP_ID
StartupWMClass=$APP_ID
Categories=Development;
MimeType=x-scheme-handler/opencode;
EOF

# 保留旧文件名（与上游 deb 一致），避免已有 GNOME/KDE 固定项失效
cat > "$DEB_ROOT/usr/share/applications/opencode-desktop.desktop" <<EOF
[Desktop Entry]
Name=OpenCode
Comment=Open source AI coding agent
Exec=$PREFIX/opencode-desktop %U
Terminal=false
Type=Application
Icon=$APP_ID
StartupWMClass=$APP_ID
NoDisplay=true
Categories=Development;
EOF

for spec in "32:32x32" "64:64x64" "128:128x128" "256:128x128@2x" "512:icon"; do
  px=${spec%%:*}
  file=${spec#*:}
  src="$APPDIR/resources/icons/$file.png"
  [ -f "$src" ] || continue
  mkdir -p "$DEB_ROOT/usr/share/icons/hicolor/${px}x${px}/apps"
  cp "$src" "$DEB_ROOT/usr/share/icons/hicolor/${px}x${px}/apps/$APP_ID.png"
done

ln -sf "$PREFIX/opencode-desktop" "$DEB_ROOT/usr/bin/opencode-desktop"

# ---------------------------------------------------------------- DEBIAN 控制文件
cat > "$DEB_ROOT/DEBIAN/control" <<EOF
Package: opencode-desktop
Version: $DEB_VER
Section: devel
Priority: optional
Architecture: $ARCH
Maintainer: opencode-loong64 <noreply@localhost>
Homepage: https://opencode.ai
Installed-Size: $(du -sk "$APPDIR" | cut -f1)
EOF
if [ -n "$DEB_DEPENDS" ]; then
  echo "Depends: $DEB_DEPENDS" >> "$DEB_ROOT/DEBIAN/control"
fi
cat >> "$DEB_ROOT/DEBIAN/control" <<EOF
Description: OpenCode desktop client (LoongArch64)
 Open source AI coding agent desktop application for LoongArch64 (loong64),
 based on Electron 43.7.7 and bundled with the opencode $OC_VERSION CLI server.
EOF

cat > "$DEB_ROOT/DEBIAN/postinst" <<'EOF'
#!/bin/sh
set -e
PREFIX=/opt/opencode-desktop
if [ -f "$PREFIX/chrome-sandbox" ]; then
  chown root:root "$PREFIX/chrome-sandbox" 2>/dev/null || true
  chmod 4755 "$PREFIX/chrome-sandbox" 2>/dev/null || true
fi
chmod 755 "$PREFIX/opencode-desktop" "$PREFIX/opencode-desktop.bin" 2>/dev/null || true
command -v update-desktop-database >/dev/null 2>&1 && update-desktop-database /usr/share/applications || true
command -v gtk-update-icon-cache >/dev/null 2>&1 && \
  gtk-update-icon-cache -f -t /usr/share/icons/hicolor 2>/dev/null || true
exit 0
EOF

cat > "$DEB_ROOT/DEBIAN/prerm" <<'EOF'
#!/bin/sh
set -e
case "$1" in
  remove|purge) rm -f /usr/bin/opencode-desktop 2>/dev/null || true ;;
esac
exit 0
EOF

cat > "$DEB_ROOT/DEBIAN/postrm" <<'EOF'
#!/bin/sh
set -e
# 升级时 dpkg 在解包新文件之后调用的是旧包 postrm upgrade：只有真正卸载才删除目录
case "$1" in
  remove|purge)
    rm -rf /opt/opencode-desktop 2>/dev/null || true
    ;;
esac
command -v update-desktop-database >/dev/null 2>&1 && update-desktop-database /usr/share/applications || true
command -v gtk-update-icon-cache >/dev/null 2>&1 && \
  gtk-update-icon-cache -f -t /usr/share/icons/hicolor 2>/dev/null || true
exit 0
EOF
chmod 755 "$DEB_ROOT/DEBIAN/postinst" "$DEB_ROOT/DEBIAN/prerm" "$DEB_ROOT/DEBIAN/postrm"
chmod 755 "$DEB_ROOT" "$DEB_ROOT/usr" "$DEB_ROOT/usr/bin" "$DEB_ROOT/usr/share" \
  "$DEB_ROOT/usr/share/applications" "$DEB_ROOT/usr/share/metainfo" "$DEB_ROOT/usr/share/icons" 2>/dev/null || true

echo "==> 打包 deb: $DEB_NAME"
rm -f "$PKG_OUT/$DEB_NAME"
if command -v dpkg-deb >/dev/null 2>&1; then
  if command -v fakeroot >/dev/null 2>&1; then
    fakeroot dpkg-deb --build -Zzstd "$DEB_ROOT" "$PKG_OUT/$DEB_NAME"
  else
    dpkg-deb --root-owner-group --build -Zzstd "$DEB_ROOT" "$PKG_OUT/$DEB_NAME"
  fi
else
  # 宿主机没有 dpkg-deb 时用 ar + zstd 手工组装（dpkg 1.22 实测可正常识别）
  CTRL="$WORK/desktop-deb-control"
  rm -rf "$CTRL"
  mkdir -p "$CTRL"
  tar --owner=0 --group=0 --numeric-owner -C "$DEB_ROOT/DEBIAN" -cf - . | zstd -q -f -T0 -15 -o "$CTRL/control.tar.zst"
  tar --owner=0 --group=0 --numeric-owner -C "$DEB_ROOT" -cf - --exclude=./DEBIAN . | zstd -q -f -T0 -15 -o "$CTRL/data.tar.zst"
  printf '2.0\n' > "$CTRL/debian-binary"
  ( cd "$CTRL" && ar rcs "$PKG_OUT/$DEB_NAME" debian-binary control.tar.zst data.tar.zst )
  rm -rf "$CTRL"
fi

( cd "$PKG_OUT" && sha256sum "$TAR_NAME" "$DEB_NAME" > SHA256SUMS )

echo
ls -lh "$PKG_OUT"
echo "==> 完成: $PKG_OUT"
