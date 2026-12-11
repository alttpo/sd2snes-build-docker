#!/bin/bash
# Rosetta 2 (used to run x86_64 containers on Apple Silicon) does not implement
# the x87 instruction `ffreep %st(0)` (DF C0), and Quartus crashes with
# "Illegal Instruction" in its bundled SQLite (hasHighPrecisionDouble).
# `fstp %st(0)` (DD D8) has the same effect (pop the x87 stack), so rewrite
# every occurrence in the .text section in place. Harmless on native x86_64.
set -euo pipefail

for lib in "$@"; do
  # .text section: VMA and file offset (hex)
  read -r vma fileoff < <(objdump -h "$lib" | awk '$2 == ".text" { print $4, $6 }')
  addrs=$(objdump -d -j .text "$lib" | grep -P '\tffreep %st\(0\)' | awk -F: '{ gsub(/ /, "", $1); print $1 }')
  n=0
  for addr in $addrs; do
    off=$(( 16#$addr - 16#$vma + 16#$fileoff ))
    bytes=$(xxd -p -s $off -l 2 "$lib")
    if [ "$bytes" != "dfc0" ]; then
      echo "unexpected bytes $bytes at offset $off in $lib" >&2
      exit 1
    fi
    printf '\xdd\xd8' | dd of="$lib" bs=1 seek=$off conv=notrunc status=none
    n=$((n+1))
  done
  [ "$n" -gt 0 ] || { echo "no ffreep %st(0) found in $lib" >&2; exit 1; }
  echo "patched $n x ffreep %st(0) in $lib"
done
