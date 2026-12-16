#!/usr/bin/env bash
# 交叉编译 opentui 0.4.5 的 libopentui.so（loongarch64-linux-gnu, GLIBC 2.36 上限）
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
WORK=${WORK:-$ROOT/work}
DEPS=${DEPS:-$WORK/deps}
ZIG=${ZIG:-$DEPS/zig/zig}
OPENTUI_TAG=${OPENTUI_TAG:-loong64-v0.4.5}
OPENTUI_REPO=${OPENTUI_REPO:-https://github.com/phorcys/opentui-loong64}
SRC=${OPENTUI_SRC:-$WORK/opentui}

[ -x "$ZIG" ] || { echo "zig not found: $ZIG (run build-deps.sh or set ZIG)" >&2; exit 1; }

if [ ! -d "$SRC/packages/core" ]; then
  git clone --depth 1 -b "$OPENTUI_TAG" "$OPENTUI_REPO" "$SRC"
  Z="$SRC/packages/core/src/zig"
  mkdir -p "$Z/vendor"
  git clone --depth 1 -b v3.2.1 https://github.com/facebook/yoga "$Z/vendor/yoga"
  git clone --depth 1 https://github.com/jacobsandlund/uucode "$Z/vendor/uucode"
  git -C "$Z/vendor/uucode" fetch --depth 1 origin 84ceda8561a17ba4a9b96ac5c583f779660bbd4e
  git -C "$Z/vendor/uucode" checkout -q FETCH_HEAD
  python3 - "$Z/build.zig.zon" <<'PY'
import sys
p = sys.argv[1]
s = open(p).read()
s = s.replace(
'''        .uucode = .{
            .url = "https://github.com/jacobsandlund/uucode/archive/84ceda8561a17ba4a9b96ac5c583f779660bbd4e.tar.gz",
            .hash = "uucode-0.1.0-ZZjBPtA_TQCWp5PIKmfm5tu1WOkKWFmBGFEMxircPfkA",
        },
        .yoga = .{
            .url = "git+https://github.com/facebook/yoga#v3.2.1",
            .hash = "N-V-__8AAOYl0gAU76B1VRPFD9AWvy2VkOef2jN0B3sISTeO",
        },''',
'''        .uucode = .{
            .path = "vendor/uucode",
        },
        .yoga = .{
            .path = "vendor/yoga",
        },''')
open(p, "w").write(s)
PY
fi

cd "$SRC/packages/core/src/zig"
rm -rf .zig-cache zig-out lib
"$ZIG" build -Doptimize=ReleaseFast -Dtarget=loongarch64-linux-gnu.2.36

LIB=$(find .zig-cache/o -type f -name libopentui.so | head -1)
[ -n "$LIB" ] || { echo "libopentui.so not found" >&2; exit 1; }
mkdir -p "$DEPS/opentui"
install -m644 "$LIB" "$DEPS/opentui/libopentui.so"
echo "$DEPS/opentui/libopentui.so"
