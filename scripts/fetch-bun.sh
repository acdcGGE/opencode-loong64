#!/usr/bin/env bash
# 获取 phorcys/bun-loong64 预编译 bun 1.4.0 (la64v1.0)
set -euo pipefail

OUT=${1:-${OUT:-./deps/bun}}
VER=${BUN_LOONG64_VERSION:-bun-loong64-1.4.0-la64v1.0}
URL=${BUN_LOONG64_URL:-https://github.com/phorcys/bun-loong64/releases/download/$VER/bun-linux-loong64-1.4.0-la64v1.0.tar.gz}

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

curl -fL --retry 3 -o "$TMP/bun.tgz" "$URL"
mkdir -p "$TMP/x" "$OUT"
tar -xzf "$TMP/bun.tgz" -C "$TMP/x"

BIN=$(find "$TMP/x" -type f -path '*/bin/bun' | head -1)
[ -n "$BIN" ] || { echo "bun binary not found in archive" >&2; exit 1; }
install -m755 "$BIN" "$OUT/bun"

if [ -n "${SYSROOT:-}" ] && command -v qemu-loongarch64 >/dev/null 2>&1; then
  qemu-loongarch64 -L "$SYSROOT" "$OUT/bun" --version
fi

echo "$OUT/bun"
