#!/usr/bin/env python3
"""Cross-platform Python build driver wrapping cmake -P build.cmake."""

import os
import shutil
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def find_cmake():
    if path := shutil.which('cmake'):
        return path
    if os.name == 'nt':
        program_files_x86 = os.environ.get('ProgramFiles(x86)', r'C:\Program Files (x86)')
        vswhere = Path(program_files_x86) / 'Microsoft Visual Studio' / 'Installer' / 'vswhere.exe'
        if vswhere.is_file():
            result = subprocess.run(
                [
                    str(vswhere),
                    '-products',
                    '*',
                    '-prerelease',
                    '-sort',
                    '-utf8',
                    '-find',
                    r'Common7\IDE\CommonExtensions\Microsoft\CMake\CMake\bin\cmake.exe',
                ],
                capture_output=True,
                text=True,
                check=False,
            )
            if result.returncode == 0:
                for line in result.stdout.splitlines():
                    candidate = line.strip()
                    if candidate and Path(candidate).is_file():
                        return candidate
        raise ValueError(
            'cmake is not on PATH, and no Visual Studio has the C++ CMake tools for Windows; '
            'install CMake'
        )
    raise ValueError('cmake is not on PATH; install CMake')


def main(argv=None):
    args = sys.argv[1:] if argv is None else list(argv)
    if '' in args:
        print("error: unknown argument ''; see 'scripts/build.py -h'", file=sys.stderr)
        return 1
    try:
        cmake = find_cmake()
    except ValueError as error:
        print(f'error: {error}', file=sys.stderr)
        return 1
    cmd = [cmake, '-D', 'BUILD_SCRIPT=python3 scripts/build.py', '-P', str(ROOT / 'build.cmake')]
    return subprocess.run([*cmd, '--', *args]).returncode


if __name__ == '__main__':
    sys.exit(main())
