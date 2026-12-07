#!/bin/sh
set -eu

CC_BIN="${CLANG:-clang}"

if ! command -v "$CC_BIN" >/dev/null 2>&1; then
    printf "=> probe-targets: skipped, %s not found\n" "$CC_BIN" >&2
    exit 1
fi

PROBE_SRC='
#include <stdint.h>
uint64_t probe_add(uint64_t a, uint64_t b)
{
    __asm__ volatile("" : "+r"(a) : "r"(b));
    return a + b;
}
'

passed=0
total=0

printf "=> probe-targets: testing target/ISA combinations with %s -std=gnu11 -ffreestanding\n" "$CC_BIN"
while IFS=: read -r triple flags; do
    [ -n "$triple" ] || continue
    total=$((total + 1))
    # shellcheck disable=SC2086
    if printf "%s\n" "$PROBE_SRC" | "$CC_BIN" --target="$triple" -std=gnu11 -ffreestanding $flags -S -x c - -o /dev/null 2>/dev/null; then
        printf "  [OK]   %-24s (%s)\n" "$triple" "$flags"
        passed=$((passed + 1))
    else
        printf "  [FAIL] %-24s (%s)\n" "$triple" "$flags"
    fi
done <<'EOF'
x86_64-linux-gnu:-O2
aarch64-linux-gnu:-O2
riscv64-linux-gnu:-O2 -march=rv64gc
riscv64-linux-gnu:-O2 -march=rv64gc_zba_zbb_zbc_zbs
riscv64-linux-gnu:-O2 -march=rv64gcv
riscv32-linux-gnu:-O2 -march=rv32imac -mabi=ilp32
riscv32-linux-gnu:-O2 -march=rv32gc -mabi=ilp32d
x86_64-freebsd:-O2
aarch64-freebsd:-O2
riscv64-freebsd:-O2 -march=rv64gc
riscv32-freebsd:-O2 -march=rv32imac -mabi=ilp32
x86_64-openbsd:-O2
aarch64-openbsd:-O2
riscv64-openbsd:-O2 -march=rv64gc
x86_64-netbsd:-O2
aarch64-netbsd:-O2
riscv64-netbsd:-O2 -march=rv64gc
riscv32-netbsd:-O2 -march=rv32imac -mabi=ilp32
x86_64-pc-windows-gnu:-O2
EOF

printf "=> probe-targets: %d of %d target combinations succeeded\n" "$passed" "$total"
test "$passed" -eq "$total"
