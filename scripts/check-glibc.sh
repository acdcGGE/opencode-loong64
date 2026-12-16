#!/usr/bin/env bash
# 校验 ELF 的最高 GLIBC 版本需求不超过给定上限
# 用法: check-glibc.sh <max-version> <elf>...
set -euo pipefail

MAX=${1:?usage: check-glibc.sh <max-version> <elf>...}
shift
rc=0

for f in "$@"; do
  highest=$(readelf -V "$f" 2>/dev/null | grep -oE 'GLIBC_[0-9]+\.[0-9]+' | sed 's/^GLIBC_//' | sort -Vu | tail -1 || true)
  if [ -z "$highest" ]; then
    echo "SKIP  $f (no GLIBC version info)"
    continue
  fi
  top=$(printf '%s\n%s\n' "$MAX" "$highest" | sort -V | tail -1)
  if [ "$top" = "$MAX" ]; then
    echo "OK    GLIBC_$highest <= $MAX  $f"
  else
    echo "BAD   GLIBC_$highest > $MAX   $f"
    rc=1
  fi
done

exit "$rc"
