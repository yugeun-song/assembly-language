#!/bin/sh
# Build one target with build.sh and immediately start debugging with debug.sh.
set -eu

SCRIPT_DIR="$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)"
SELF="$(basename -- "$0")"

usage() {
    printf 'usage: %s <preset> <target> [debug/run.py options ...]\n' "$SELF"
    printf '\nExamples:\n'
    printf '  ./%s x86_64-linux-gcc x86_64/abi/standalone_main\n' "$SELF"
    printf '  ./%s riscv64-linux-gcc riscv/rv64/abi/standalone_main --gdb-port 1234\n' "$SELF"
}

if [ "$#" -eq 0 ]; then
    usage >&2
    exit 1
fi
case "$1" in
    -h|--help)
        usage
        exit 0
        ;;
esac
if [ "$#" -lt 2 ]; then
    printf "error: expected <preset> and <target>; see '%s -h'\n" "$SELF" >&2
    exit 1
fi

preset="$1"
target="$2"
shift 2

case "$preset" in
    *-*-gcc|*-*-clang) ;;
    *)
        printf "error: invalid preset '%s' (expected <arch>-<os>-<gcc|clang>)\n" "$preset" >&2
        exit 1
        ;;
esac
case "$target" in
    -*|'')
        printf "error: invalid target '%s' (expected <dir>/<name>)\n" "$target" >&2
        exit 1
        ;;
esac

profile=debug
if [ "$#" -gt 0 ]; then
    set -- "$@" --__END_OPTS__
    while [ "$1" != --__END_OPTS__ ]; do
        case "$1" in
            --profile)
                shift
                if [ "$1" = --__END_OPTS__ ]; then
                    printf 'error: --profile requires a value (debug, sanitize, release)\n' >&2
                    exit 1
                fi
                profile="$1"
                ;;
            --profile=*)
                profile="${1#--profile=}"
                ;;
            *)
                set -- "$@" "$1"
                ;;
        esac
        shift
    done
    shift
fi

case "$profile" in
    debug|sanitize|release) ;;
    *)
        printf "error: invalid profile '%s' (expected debug, sanitize, or release)\n" "$profile" >&2
        exit 1
        ;;
esac

"$SCRIPT_DIR/build.sh" "$profile" "$preset" "TARGET=$target"

suffix=''
case "$preset" in
    *-windows-*) suffix='.exe' ;;
esac
binary="bin/$preset/$profile/$target$suffix"

exec "$SCRIPT_DIR/debug.sh" "$@" "$binary"
