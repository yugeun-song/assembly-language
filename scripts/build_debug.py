#!/usr/bin/env python3
"""Build one target with scripts/build.py and immediately start debugging with scripts/run.py."""

import re
import subprocess
import sys
from pathlib import Path

from run import HOST_OS, MODES

ROOT = Path(__file__).resolve().parents[1]
PRESET_RE = re.compile(r'^[a-z0-9_]+-[a-z0-9_]+-(gcc|clang)$')
TARGET_RE = re.compile(r'^[A-Za-z0-9_+./-]+$')


def usage():
    print('usage: scripts/build_debug.py <preset> <target> [debug/run.py options ...]')
    print()
    print('Examples:')
    print('  python scripts/build_debug.py x86_64-windows-clang x86_64/abi/standalone_main')
    print(
        '  python scripts/build_debug.py riscv64-linux-gcc riscv/rv64/abi/standalone_main '
        '--wsl-distro archlinux'
    )
    print(
        '  python scripts/build_debug.py riscv64-linux-gcc riscv/rv64/abi/standalone_main '
        '--wsl-distro archlinux --gdb-port 1234'
    )


def main(argv=None):
    args = sys.argv[1:] if argv is None else list(argv)
    if not args or args[0] in ('-h', '--help'):
        usage()
        return 0 if args else 1
    if len(args) < 2:
        print(
            "error: expected <preset> and <target>; see 'scripts/build_debug.py -h'",
            file=sys.stderr,
        )
        return 1

    preset, target = args[0], args[1]
    if not PRESET_RE.fullmatch(preset):
        print(
            f"error: invalid preset '{preset}' (expected <arch>-<os>-<gcc|clang>)",
            file=sys.stderr,
        )
        return 1
    if target.startswith('-') or not TARGET_RE.fullmatch(target):
        print(
            f"error: invalid target '{target}' "
            '(expected <dir>/<name>, e.g. x86_64/abi/standalone_main)',
            file=sys.stderr,
        )
        return 1

    profile = 'debug'
    wsl_enabled = False
    wsl_distro = ''
    wsl_dir = ''
    debug_args = []
    has_debug_mode = False

    idx = 2
    while idx < len(args):
        word = args[idx]
        if word == '--profile':
            if idx + 1 >= len(args):
                print(
                    'error: --profile requires a value (debug, sanitize, release)', file=sys.stderr
                )
                return 1
            profile = args[idx + 1].lower()
            idx += 2
            continue
        if word.startswith('--profile='):
            profile = word.split('=', 1)[1].lower()
            idx += 1
            continue
        if word == '--wsl':
            wsl_enabled = True
            debug_args.append(word)
            idx += 1
            continue
        if word == '--wsl-distro':
            if idx + 1 >= len(args):
                print('error: --wsl-distro requires a distribution name', file=sys.stderr)
                return 1
            wsl_enabled = True
            wsl_distro = args[idx + 1]
            debug_args.extend([word, wsl_distro])
            idx += 2
            continue
        if word.startswith('--wsl-distro='):
            wsl_enabled = True
            wsl_distro = word.split('=', 1)[1]
            debug_args.append(word)
            idx += 1
            continue
        if word == '--wsl-dir':
            if idx + 1 >= len(args):
                print('error: --wsl-dir requires a directory path', file=sys.stderr)
                return 1
            wsl_dir = args[idx + 1]
            debug_args.extend([word, wsl_dir])
            idx += 2
            continue
        if word.startswith('--wsl-dir='):
            wsl_dir = word.split('=', 1)[1]
            debug_args.append(word)
            idx += 1
            continue
        if word in ('--debug', '--gdb-port', '--socket') or word.startswith(
            ('--gdb-port=', '--socket=')
        ):
            has_debug_mode = True
        debug_args.append(word)
        idx += 1

    if profile not in MODES:
        print(
            f"error: invalid profile '{profile}' (expected {', '.join(MODES)})",
            file=sys.stderr,
        )
        return 1
    if wsl_dir and not wsl_enabled:
        print('error: --wsl-dir requires --wsl or --wsl-distro', file=sys.stderr)
        return 1
    if wsl_enabled and HOST_OS != 'windows':
        print('error: --wsl and --wsl-distro apply on a Windows host only', file=sys.stderr)
        return 1

    build_args = [profile, preset, f'TARGET={target}']
    if wsl_enabled:
        build_args.append(f'WSL={wsl_distro}' if wsl_distro else 'WSL')
    if wsl_dir:
        build_args.append(f'WSL_DIR={wsl_dir}')

    build_status = subprocess.run(
        [sys.executable, str(ROOT / 'scripts' / 'build.py'), *build_args]
    ).returncode
    if build_status != 0:
        return build_status

    suffix = '.exe' if '-windows-' in preset else ''
    binary = f'bin/{preset}/{profile}/{target}{suffix}'
    if HOST_OS == 'windows' and not wsl_enabled:
        binary = binary.replace('/', '\\')

    run_args = [] if has_debug_mode else ['--debug']
    run_args.extend(debug_args)
    run_args.append(binary)
    return subprocess.run([sys.executable, str(ROOT / 'scripts' / 'run.py'), *run_args]).returncode


if __name__ == '__main__':
    sys.exit(main())
