#!/usr/bin/env bash
# 交叉编译 @parcel/watcher 2.5.1 的 watcher.node（loongarch64 glibc）
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
WORK=${WORK:-$ROOT/work}
DEPS=${DEPS:-$WORK/deps}
SRC=${PARCEL_WATCHER_SRC:-$WORK/parcel-watcher}
NAA=${NAA_SRC:-$WORK/naa/package}
NODE_INCLUDE=${NODE_INCLUDE:-/usr/include/node}
CROSS_CXX=${CROSS_CXX:-loongarch64-linux-gnu-g++}

command -v "$CROSS_CXX" >/dev/null 2>&1 || { echo "cross c++ not found: $CROSS_CXX" >&2; exit 1; }
[ -f "$NODE_INCLUDE/node_api.h" ] || { echo "node_api.h not found under $NODE_INCLUDE (set NODE_INCLUDE)" >&2; exit 1; }

if [ ! -f "$SRC/package/binding.gyp" ]; then
  mkdir -p "$SRC"
  curl -fL --retry 3 -o "$WORK/watcher-2.5.1.tgz" https://registry.npmjs.org/@parcel/watcher/-/watcher-2.5.1.tgz
  tar -xzmf "$WORK/watcher-2.5.1.tgz" -C "$SRC"
fi
if [ ! -f "$NAA/napi.h" ]; then
  mkdir -p "$WORK/naa"
  curl -fL --retry 3 -o "$WORK/node-addon-api-7.1.1.tgz" https://registry.npmjs.org/node-addon-api/-/node-addon-api-7.1.1.tgz
  tar -xzmf "$WORK/node-addon-api-7.1.1.tgz" -C "$WORK/naa"
fi

cd "$SRC/package"
mkdir -p "$DEPS/parcel-watcher"
"$CROSS_CXX" -shared -fPIC -O2 -std=c++17 \
  -DNAPI_DISABLE_CPP_EXCEPTIONS -DWATCHMAN -DINOTIFY -DBRUTE_FORCE \
  -I"$NAA" -I"$NODE_INCLUDE" \
  src/binding.cc src/Watcher.cc src/Backend.cc src/DirTree.cc src/Glob.cc src/Debounce.cc \
  src/watchman/BSER.cc src/watchman/WatchmanBackend.cc src/shared/BruteForceBackend.cc \
  src/linux/InotifyBackend.cc src/unix/legacy.cc \
  -pthread -o "$DEPS/parcel-watcher/watcher.node"

echo "$DEPS/parcel-watcher/watcher.node"
