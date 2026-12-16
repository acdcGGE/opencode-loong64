#!/bin/sh
# Launcher for the loong64 opencode binary: resolve the real directory through symlinks,
# add the bundled runtime libraries to the search path, and disable Bun's JSC JIT
# (Bun 1.4.0's JavaScriptCore JIT on LoongArch64 miscompiles and breaks auth after warm-up).
self=$0
while [ -L "$self" ]; do
  dir=$(CDPATH= cd -- "$(dirname -- "$self")" && pwd)
  link=$(readlink "$self")
  case $link in
    /*) self=$link ;;
    *) self=$dir/$link ;;
  esac
done
DIR=$(CDPATH= cd -- "$(dirname -- "$self")" && pwd)
export LD_LIBRARY_PATH="$DIR${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
if [ -z "${BUN_JSC_useJIT+x}" ]; then
  export BUN_JSC_useJIT=0
fi
exec "$DIR/opencode.bin" "$@"
