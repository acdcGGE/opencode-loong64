#!/bin/sh
# Launcher for the LoongArch64 opencode desktop app.
# 1) Resolve the real directory even when invoked through /usr/bin symlink.
# 2) Clear ELECTRON_RUN_AS_NODE so an inherited environment cannot turn Electron into Node.
# 3) Default to X11 Ozone: some loong64 Chromium builds select Wayland and fail to connect.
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
unset ELECTRON_RUN_AS_NODE
ozone=${OPENCODE_DESKTOP_OZONE_PLATFORM:-x11}
export ELECTRON_OZONE_PLATFORM_HINT="$ozone"
exec "$DIR/opencode-desktop.bin" --ozone-platform="$ozone" "$@"
