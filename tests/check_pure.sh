#!/usr/bin/env bash
# Purity gate: the SparkOS image must be assembly plus linker scripts only.
set -euo pipefail
cd "$(dirname "$0")/.."

status=0
note() { echo "purity: $*" >&2; status=1; }

# 1. No compiled-language sources anywhere in the kernel tree.
if find kernel -type f \( -name '*.c' -o -name '*.h' -o -name '*.cc' \
     -o -name '*.cpp' -o -name '*.rs' \) | grep -q .; then
  note "non-assembly source found under kernel/"
fi

# 2. The build must not reference a C/C++ compiler.
if grep -nE '(^|[^A-Za-z])(gcc|clang|g\+\+|clang\+\+|[$][(]CC[)])' Makefile; then
  note "Makefile references a C/C++ compiler"
fi

for board in virt rpi3; do
  elf="build/$board/sparkos.elf"
  if [ ! -f "$elf" ]; then
    note "missing $elf"
    continue
  fi

  # 3. No interpreter, no shared-library dependencies.
  if readelf -lW "$elf" | grep -q 'INTERP'; then
    note "$board has a program interpreter"
  fi
  if readelf -d "$elf" 2>/dev/null | grep -q 'NEEDED'; then
    note "$board has dynamic library dependencies"
  fi

  # 4. No unresolved symbols: everything is resolved inside the image.
  if readelf -sW "$elf" | awk '$7 == "UND" && $8 != "" { f = 1 } END { exit !f }'; then
    note "$board has undefined symbols"
  fi

  # 5. Loadable sections are only text, rodata and bss.
  bad=$(readelf -SW "$elf" | sed -n 's/^ *\[ *[0-9]*\] *\([^ ]*\).*/\1/p' \
        | grep -vE '^(NULL|\.text|\.rodata|\.bss|\.symtab|\.strtab|\.shstrtab)$' || true)
  if [ -n "$bad" ]; then
    note "$board has unexpected sections: $bad"
  fi
done

if [ "$status" -eq 0 ]; then
  echo "purity: ok (assembly, static, no C runtime)"
fi
exit "$status"
