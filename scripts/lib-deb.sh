#!/usr/bin/env bash
# 公共函数：把已组装好的 deb 根目录（含 DEBIAN/）打成 .deb
# 有 dpkg-deb 时用 dpkg-deb -Zzstd；否则用 ar + zstd 手工组装（dpkg 1.22 实测可识别）。

build_deb() {
  local debroot=$1 out=$2 tmp=${3:-$(dirname "$out")}
  rm -f "$out"
  if command -v dpkg-deb >/dev/null 2>&1; then
    chmod 755 "$debroot"
    if command -v fakeroot >/dev/null 2>&1; then
      fakeroot dpkg-deb --build -Zzstd "$debroot" "$out"
    else
      dpkg-deb --root-owner-group --build -Zzstd "$debroot" "$out"
    fi
    return 0
  fi
  local ctrl="$tmp/.deb-control.$$"
  rm -rf "$ctrl"
  mkdir -p "$ctrl"
  tar --owner=0 --group=0 --numeric-owner -C "$debroot/DEBIAN" -cf - . | zstd -q -f -T0 -15 -o "$ctrl/control.tar.zst"
  tar --owner=0 --group=0 --numeric-owner -C "$debroot" -cf - --exclude=./DEBIAN . | zstd -q -f -T0 -15 -o "$ctrl/data.tar.zst"
  printf '2.0\n' > "$ctrl/debian-binary"
  ( cd "$ctrl" && ar rcs "$out" debian-binary control.tar.zst data.tar.zst )
  rm -rf "$ctrl"
}
