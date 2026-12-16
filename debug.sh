#!/bin/sh
# Debug a built binary using scripts/run.py.
set -eu

SCRIPT_DIR="$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)"
SELF="$(basename -- "$0")"

usage() {
    printf 'usage: %s [run.py options ...] <binary>\n' "$SELF"
    printf '\nExamples:\n'
    printf '  ./%s bin/x86_64-linux-gcc/debug/x86_64/abi/standalone_main\n' "$SELF"
    printf '  ./%s --gdb-port 1234 bin/riscv64-linux-gcc/debug/riscv/rv64/abi/standalone_main\n' "$SELF"
}

if [ "$#" -eq 0 ]; then
    usage >&2
    exit 1
fi

has_debug_mode=0
for arg in "$@"; do
    case "$arg" in
        -h|--help)
            usage
            exit 0
            ;;
        --debug|--gdb-port|--gdb-port=*|--socket|--socket=*)
            has_debug_mode=1
            ;;
    esac
done

PYTHON_BIN="$(command -v python3 || command -v python || true)"
if [ -z "$PYTHON_BIN" ]; then
    printf 'error: python3 is not on PATH; install Python 3\n' >&2
    exit 1
fi

if [ "$has_debug_mode" -eq 1 ]; then
    exec "$PYTHON_BIN" "$SCRIPT_DIR/scripts/run.py" "$@"
fi
exec "$PYTHON_BIN" "$SCRIPT_DIR/scripts/run.py" --debug "$@"
