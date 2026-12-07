#!/bin/sh
set -eu

ROOT_DIR="$(cd -- "$(dirname -- "$0")/.." && pwd)"
CC_BIN="${CLANG:-clang}"
WORK_DIR="${BSD_WORK_DIR:-/tmp/bsd-verify}"

FREEBSD_REL="${FREEBSD_REL:-15.1-RELEASE}"
NETBSD_REL="${NETBSD_REL:-11.1}"
OPENBSD_REL="${OPENBSD_REL:-8.0}"
OPENBSD_SHORT="$(printf "%s" "$OPENBSD_REL" | tr -d '.')"

cleanup() {
    if [ "${KEEP_BSD_CACHE:-0}" != "1" ]; then
        rm -rf "$WORK_DIR"
    fi
}
trap cleanup EXIT

mkdir -p "$WORK_DIR"

printf "======================================================================\n"
printf "1. Downloading Official BSD Base Sets & Boot Media into %s\n" "$WORK_DIR"
printf "======================================================================\n"
if [ ! -d "$WORK_DIR/sysroot-freebsd/usr/include" ]; then
    mkdir -p "$WORK_DIR/sysroot-freebsd"
    printf "=> fetching FreeBSD %s base.txz...\n" "$FREEBSD_REL"
    curl -sSL "https://download.freebsd.org/releases/amd64/${FREEBSD_REL}/base.txz" -o "$WORK_DIR/fbsd-base.txz"
    tar -xf "$WORK_DIR/fbsd-base.txz" -C "$WORK_DIR/sysroot-freebsd" ./usr/include ./usr/lib ./lib 2>/dev/null || true
    rm -f "$WORK_DIR/fbsd-base.txz"
fi

if [ ! -d "$WORK_DIR/sysroot-netbsd/usr/include" ]; then
    mkdir -p "$WORK_DIR/sysroot-netbsd"
    printf "=> fetching NetBSD %s base.tar.xz & comp.tar.xz...\n" "$NETBSD_REL"
    curl -sSL "https://cdn.netbsd.org/pub/NetBSD/NetBSD-${NETBSD_REL}/amd64/binary/sets/base.tar.xz" -o "$WORK_DIR/nbsd-base.tar.xz"
    curl -sSL "https://cdn.netbsd.org/pub/NetBSD/NetBSD-${NETBSD_REL}/amd64/binary/sets/comp.tar.xz" -o "$WORK_DIR/nbsd-comp.tar.xz"
    tar -xf "$WORK_DIR/nbsd-base.tar.xz" -C "$WORK_DIR/sysroot-netbsd" ./usr/include ./usr/lib ./lib 2>/dev/null || true
    tar -xf "$WORK_DIR/nbsd-comp.tar.xz" -C "$WORK_DIR/sysroot-netbsd" ./usr/include ./usr/lib 2>/dev/null || true
    rm -f "$WORK_DIR/nbsd-base.tar.xz" "$WORK_DIR/nbsd-comp.tar.xz"
fi

if [ ! -d "$WORK_DIR/sysroot-openbsd/usr/include" ]; then
    mkdir -p "$WORK_DIR/sysroot-openbsd"
    printf "=> fetching OpenBSD %s base%s.tgz & comp%s.tgz...\n" "$OPENBSD_REL" "$OPENBSD_SHORT" "$OPENBSD_SHORT"
    curl -sSL "https://cdn.openbsd.org/pub/OpenBSD/${OPENBSD_REL}/amd64/base${OPENBSD_SHORT}.tgz" -o "$WORK_DIR/obsd-base.tgz"
    curl -sSL "https://cdn.openbsd.org/pub/OpenBSD/${OPENBSD_REL}/amd64/comp${OPENBSD_SHORT}.tgz" -o "$WORK_DIR/obsd-comp.tgz"
    tar -xzf "$WORK_DIR/obsd-base.tgz" -C "$WORK_DIR/sysroot-openbsd" ./usr/include ./usr/lib 2>/dev/null || true
    tar -xzf "$WORK_DIR/obsd-comp.tgz" -C "$WORK_DIR/sysroot-openbsd" ./usr/include ./usr/lib 2>/dev/null || true
    rm -f "$WORK_DIR/obsd-base.tgz" "$WORK_DIR/obsd-comp.tgz"
fi

printf "\n======================================================================\n"
printf "2. Cross-Linking Executables Against Genuine FreeBSD, NetBSD & OpenBSD libc\n"
printf "======================================================================\n"
for bsd in freebsd netbsd openbsd; do
    sysroot="$WORK_DIR/sysroot-$bsd"
    outdir="$WORK_DIR/bin-$bsd"
    mkdir -p "$outdir"
    CFLAGS_BSD="--target=x86_64-$bsd --sysroot=$sysroot -fuse-ld=lld -std=gnu11 -O2 -Wall -Wextra -pedantic -I$ROOT_DIR"
    # shellcheck disable=SC2086
    "$CC_BIN" $CFLAGS_BSD "$ROOT_DIR/common/intrinsics/bit_builtins.c" -o "$outdir/bit_builtins"
    # shellcheck disable=SC2086
    "$CC_BIN" $CFLAGS_BSD "$ROOT_DIR/x86_64/abi/standalone_main.S" -o "$outdir/standalone_main"
    # shellcheck disable=SC2086
    # shellcheck disable=SC2086
    # shellcheck disable=SC2086
    # shellcheck disable=SC2086

    interp="$(llvm-readelf -l "$outdir/standalone_main" | awk -F'[][]' '/Requesting program interpreter/ {print $2}')"
    needed="$(llvm-readelf -d "$outdir/standalone_main" | awk -F'[][]' '/NEEDED/ {print $2}' | tr '\n' ' ')"
    [ -z "$needed" ] && needed="static-libc.a"
    printf "  [LINK OK] x86_64-%-8s  2 binaries (interp: %-22s libc: %s)\n" "$bsd" "$interp" "$needed"
done

printf "\n======================================================================\n"
printf "3. Full-System QEMU/KVM Boot & Execution on Genuine FreeBSD Kernel\n"
printf "======================================================================\n"
if command -v qemu-system-x86_64 >/dev/null 2>&1 && [ -r /dev/kvm ]; then
    ISO_VER="${FREEBSD_REL%%-*}"
    if [ ! -f "$WORK_DIR/fbsd-bootonly.iso" ]; then
        printf "=> fetching FreeBSD %s bootonly ISO...\n" "$FREEBSD_REL"
        curl -sSL "https://download.freebsd.org/releases/amd64/amd64/ISO-IMAGES/${ISO_VER}/FreeBSD-${FREEBSD_REL}-amd64-bootonly.iso.xz" \
            -o "$WORK_DIR/fbsd-bootonly.iso.xz"
        xz -d "$WORK_DIR/fbsd-bootonly.iso.xz"
    fi

    tar -czf "$WORK_DIR/fbsd-bins.tar" -C "$WORK_DIR/bin-freebsd" .
    truncate -s 4M "$WORK_DIR/fbsd-bins.img"
    dd if="$WORK_DIR/fbsd-bins.tar" of="$WORK_DIR/fbsd-bins.img" conv=notrunc status=none

    python3 - "$WORK_DIR/fbsd-bootonly.iso" "$WORK_DIR/fbsd-bins.img" <<'PYEOF'
import os
import select
import subprocess
import sys
import time

iso_path, disk_path = sys.argv[1], sys.argv[2]


def send_slow(proc, data: bytes, delay: float = 0.03):
    for b in data:
        proc.stdin.write(bytes([b]))
        proc.stdin.flush()
        time.sleep(delay)


cmd = [
    'qemu-system-x86_64',
    '-enable-kvm',
    '-m', '1024',
    '-smp', '2',
    '-nographic',
    '-no-reboot',
    '-cdrom', iso_path,
    '-drive', f'file={disk_path},format=raw,if=virtio',
]

proc = subprocess.Popen(
    cmd,
    stdin=subprocess.PIPE,
    stdout=subprocess.PIPE,
    stderr=subprocess.STDOUT,
    bufsize=0,
)

buf = b''
stage = 0
start = time.time()
expected = [
    b'EXIT_OK:bit_builtins',
    b'EXIT_OK:standalone_main',
]

try:
    while time.time() - start < 60:
        r, _, _ = select.select([proc.stdout], [], [], 0.2)
        if r:
            chunk = os.read(proc.stdout.fileno(), 4096)
            if not chunk:
                break
            buf += chunk
            if stage == 0 and b'Autoboot in' in buf:
                send_slow(proc, b'3')
                stage = 1
            elif stage == 1 and b'OK ' in buf[-16:]:
                send_slow(proc, b'set console="comconsole"\r')
                stage = 2
            elif stage == 2 and b'OK ' in buf[-16:]:
                send_slow(proc, b'boot -s\r')
                stage = 3
            elif stage == 3 and b'pathname of shell' in buf:
                send_slow(proc, b'\r')
                stage = 4
            elif stage == 4 and b'# ' in buf[-32:]:
                cmds = (
                    b'uname -srm\r'
                    b'mdconfig -a -t malloc -s 16m -u 0 && newfs /dev/md0 >/dev/null 2>&1 && mount /dev/md0 /tmp\r'
                    b'tar -xf /dev/vtbd0 -C /tmp\r'
                    b'for p in bit_builtins standalone_main; do '
                    b'echo "=== [FreeBSD KVM] $p ==="; /tmp/$p && echo "EXIT_OK:$p"; done\r'
                    b'poweroff\r'
                )
                send_slow(proc, cmds, 0.01)
                stage = 5
            if stage == 5 and all(tag in buf for tag in expected):
                time.sleep(1.0)
                break
finally:
    if proc.poll() is None:
        proc.terminate()
        try:
            proc.wait(timeout=3)
        except subprocess.TimeoutExpired:
            proc.kill()

text = buf.decode('utf-8', errors='replace')
for line in text.splitlines():
    if any(k in line for k in ('FreeBSD 15.', '=== [FreeBSD KVM]', 'sample  :', 'clz     :', 'ctz     :', 'popcnt  :',
                               'bswap64 :', 'x86_64 standalone .S:', 'EXIT_OK:')):
        print(f'  {line.strip()}')

if not all(tag in buf for tag in expected):
    sys.exit('=> verify-bsd-kvm: FAILED to run all binaries in FreeBSD KVM')
print('=> verify-bsd-kvm: both FreeBSD ELF binaries executed and passed on genuine FreeBSD kernel via KVM')
PYEOF
else
    printf "  [SKIP] QEMU/KVM execution skipped (/dev/kvm or qemu-system-x86_64 unavailable)\n"
fi
