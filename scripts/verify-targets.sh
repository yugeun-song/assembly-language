#!/bin/sh
set -eu

ROOT_DIR="$(cd -- "$(dirname -- "$0")/.." && pwd)"
CC_BIN="${CLANG:-clang}"
LLD_LINK="${LLD_LINK_BIN:-lld-link}"
TMP_DIR="$(mktemp -d)"
cleanup() {
    if [ -d "$TMP_DIR/wineprefix" ] && command -v wineserver >/dev/null 2>&1; then
        WINEPREFIX="$TMP_DIR/wineprefix" wineserver -k
    fi
    rm -rf "$TMP_DIR"
}
trap cleanup EXIT

printf "== Linux preset tests (native and QEMU user mode)\n"
presets=$("$ROOT_DIR/build.sh" -h | awk '/^  [a-z0-9_]+-linux-(gcc|clang)$/ { print $1 }')
if [ -z "$presets" ]; then
    printf "  [SKIP] no Linux preset has its compiler and sysroot on this host\n"
fi
for preset in x86_64-linux-gcc x86_64-linux-clang aarch64-linux-gcc aarch64-linux-clang \
    riscv64-linux-gcc riscv64-linux-clang; do
    if printf '%s\n' "$presets" | grep -Fxq "$preset"; then
        "$ROOT_DIR/build.sh" check "$preset"
        python3 "$ROOT_DIR/scripts/runtime.py" test "$preset"
    else
        printf "  [SKIP] %s lacks its compiler or sysroot\n" "$preset"
    fi
done

printf "\n== Windows PE32+ (Clang, lld-link and Wine UCRT)\n"
if command -v "$CC_BIN" >/dev/null 2>&1 && command -v "$LLD_LINK" >/dev/null 2>&1 &&
    command -v wine >/dev/null 2>&1 && [ -d /usr/include/wine/msvcrt ] &&
    [ -f /usr/lib/wine/x86_64-windows/libucrtbase.a ]; then
    cat <<'EOF' >"$TMP_DIR/win_crt_entry.c"
int main(void);
void __declspec(dllimport) ExitProcess(unsigned int status);
void mainCRTStartup(void)
{
    int ret = main();
    ExitProcess((unsigned int)ret);
}
EOF
    WIN_CFLAGS="--target=x86_64-pc-windows-gnu -std=gnu11 -O2 -Wall -Wextra -pedantic -I$ROOT_DIR -isystem /usr/include/wine/msvcrt -isystem /usr/include/wine/windows"
    # shellcheck disable=SC2086
    "$CC_BIN" $WIN_CFLAGS -c "$TMP_DIR/win_crt_entry.c" -o "$TMP_DIR/win_crt_entry.obj"

    export WINEDEBUG=-all
    export WINEPREFIX="$TMP_DIR/wineprefix"
    export XDG_RUNTIME_DIR="$TMP_DIR/xdg"
    mkdir -p "$XDG_RUNTIME_DIR"
    chmod 700 "$XDG_RUNTIME_DIR"

    run_win_target() {
        label="$1"
        shift
        objs="$TMP_DIR/win_crt_entry.obj"
        for src in "$@"; do
            base="$(basename -- "$src")"
            obj="$TMP_DIR/${label}_${base}.obj"
            # shellcheck disable=SC2086
            "$CC_BIN" $WIN_CFLAGS -c "$ROOT_DIR/$src" -o "$obj"
            objs="$objs $obj"
        done
        exe="$TMP_DIR/${label}.exe"
        # shellcheck disable=SC2086
        "$LLD_LINK" /nologo /subsystem:console /entry:mainCRTStartup /out:"$exe" \
            $objs /usr/lib/wine/x86_64-windows/libucrtbase.a /usr/lib/wine/x86_64-windows/libkernel32.a
        output="$(wine "$exe" 2>/dev/null)"
        if [ "$label" = standalone_main ]; then
            printf '%s\n' "$output" | grep -Fq '120 + 30 = 150'
        fi
        printf "  [OK]   x86_64-windows-clang   %-28s (PE32+ .exe executed via Wine UCRT)\n" "$label"
    }

    run_win_target "common_bit_builtins" "common/intrinsics/bit_builtins.c"
    run_win_target "standalone_main" "x86_64/abi/standalone_main.S"
else
    printf "  [SKIP] Windows PE32+ execution skipped (missing clang, lld-link, or wine dev libraries)\n"
fi

printf "\n== BSD target and assembly object tests\n"
"$ROOT_DIR/scripts/probe-targets.sh"

for bsd_os in freebsd openbsd netbsd; do
    for arch in x86_64 aarch64 riscv64; do
        source_arch="$arch"
        case "$arch" in
            riscv64) source_arch=riscv/rv64 ;;
        esac
        "$CC_BIN" --target="$arch-$bsd_os" -I"$ROOT_DIR" \
            -c "$ROOT_DIR/$source_arch/abi/standalone_main.S" -o "$TMP_DIR/${arch}_${bsd_os}.o"
        printf "  [OK]   %s-%s (.S object)\n" "$arch" "$bsd_os"
    done
done

"$CC_BIN" --target=riscv32-netbsd -I"$ROOT_DIR" \
    -c "$ROOT_DIR/riscv/rv32/abi/standalone_main.S" -o "$TMP_DIR/riscv32_netbsd.o"
printf "  [OK]   riscv32-netbsd (.S object)\n"

printf "\n=> verify-targets: all available checks passed\n"
