#!/usr/bin/env python3
"""Inspect source files, compile databases, and built binaries."""

# PYTHON_ARGCOMPLETE_OK

import argparse
import json
import re
import shlex
import shutil
import subprocess
import sys
from pathlib import Path

from run import BUILD_ROOT, ROOT, complete, invoke, tool


def cache(preset):
    path = BUILD_ROOT / 'build' / preset / 'CMakeCache.txt'
    if not path.is_file():
        return {}
    entries = (line.partition('=') for line in path.read_text(errors='replace').splitlines())
    return {key.split(':', 1)[0]: value for key, sep, value in entries if ':' in key and sep}


def companion(compiler, name):
    if not compiler or not Path(compiler).is_file():
        return shutil.which(name)
    result = subprocess.run(
        [compiler, f'-print-prog-name={name}'],
        capture_output=True,
        text=True,
        check=False,
    )
    return shutil.which(result.stdout.strip()) or shutil.which(name)


CONFIGS = ('Debug', 'Sanitize', 'Release')
TOOL_FILES = (
    'compile_commands.json',
    'tags',
    'cscope.files',
    'cscope.out',
    'cscope.in.out',
    'cscope.po.out',
)
GNU_ONLY = {'-fkeep-inline-functions', '-fkeep-static-functions'}
FAMILY_SUFFIX = {'gcc': 'objdump', 'clang': 'llvm-objdump'}


def tracked_sources():
    result = subprocess.run(
        ['git', 'ls-files', '-z', '--', '*.c', '*.h', '*.S', '*.s'],
        cwd=ROOT,
        capture_output=True,
        text=True,
        check=True,
    )
    return [ROOT / name for name in result.stdout.split('\0') if name and (ROOT / name).is_file()]


def check_sources(args):
    paths = tracked_sources()
    if args.command in ('format', 'format-check'):
        files = [
            path
            for path in paths
            if path.is_relative_to(BUILD_ROOT) and path.suffix in ('.c', '.h')
        ]
        flags = ['-i'] if args.command == 'format' else ['--dry-run', '--Werror']
        return invoke([tool('clang-format'), *flags, *files], cwd=ROOT)
    if args.command == 'check-agents':
        paths = [ROOT / n for n in ('AGENTS.md', 'CLAUDE.md', 'GEMINI.md')]
        content = [p.read_bytes() for p in paths if p.is_file() and not p.is_symlink()]
        if len(content) != len(paths) or len(set(content)) != 1:
            raise ValueError('AGENTS.md, CLAUDE.md, and GEMINI.md must be identical regular files')
        print('=> check-agents: files are identical')
        return 0
    if args.command == 'check-column-limit':
        source_files = [path for path in paths if path.is_relative_to(BUILD_ROOT)]
        return invoke(
            [
                sys.executable,
                ROOT / 'scripts/check-column-limit.py',
                str(args.limit),
                tool('clang-format'),
                *source_files,
            ],
            cwd=ROOT,
        )
    return invoke([sys.executable, ROOT / 'scripts' / f'{args.command}.py', *paths], cwd=ROOT)


def database(args):
    cmake = (ROOT / 'CMakeLists.txt').is_file()
    if args.preset and not re.fullmatch(r'[a-z0-9_]+-[a-z0-9_]+-(gcc|clang)', args.preset):
        raise ValueError(f'invalid target preset: {args.preset}')
    if not cmake:
        main = BUILD_ROOT / 'compile_commands.json'
    elif args.preset:
        main = BUILD_ROOT / 'build' / args.preset / 'compile_commands.json'
    else:
        profiles = sorted((BUILD_ROOT / 'build').glob('*/compile_commands.json'))
        if len(profiles) != 1:
            raise ValueError('choose --preset for the compile database of an existing build')
        main = profiles[0]
    if not main.is_file():
        raise ValueError(f'generate the compilation database first; missing {main}')
    entries = []
    seen = set()
    other_root = main.parent.parent if cmake else BUILD_ROOT
    others = sorted(other_root.glob('*/compile_commands.json')) if args.merge else []
    for path in (main, *(p for p in others if p != main)):
        for entry in json.loads(path.read_text()):
            words = entry.get('arguments')
            if words and '-DCMAKE_INTDIR=' in ' '.join(words):
                stamp = ' '.join(words)
            else:
                stamp = entry.get('command', '')
            configs = [
                config
                for config in CONFIGS
                if f'CMAKE_INTDIR=\\"{config}\\"' in stamp
                or f'{config}/' in str(entry.get('output', ''))
            ]
            if configs and args.mode.title() not in configs:
                continue
            key = str(Path(entry['directory']) / entry['file'])
            if key in seen:
                continue
            seen.add(key)
            if words is not None:
                entry['arguments'] = [word for word in words if word not in GNU_ONLY]
            elif 'command' in entry:
                for flag in GNU_ONLY:
                    entry['command'] = re.sub(rf'(?<!\S){flag}(?!\S)', '', entry['command'])
            entries.append(entry)
    if not entries:
        raise ValueError(f'no {args.mode} compile commands found in {main}')
    return main, entries


def write_database(path, entries):
    path.parent.mkdir(parents=True, exist_ok=True)
    text = json.dumps(entries, indent=2) + '\n'
    if not path.exists() or path.read_text() != text:
        path.write_text(text)
    print(f'=> {len(entries)} compile commands in {path}')


def generate_index(args):
    _, entries = database(args)
    if (ROOT / 'CMakeLists.txt').is_file() or args.merge:
        # Keep each raw compiler database available for the next index regeneration.
        destination = BUILD_ROOT / 'compile_commands.json'
        if args.merge and not (ROOT / 'CMakeLists.txt').is_file():
            destination = BUILD_ROOT / 'build' / 'merged-compdb' / 'compile_commands.json'
        write_database(destination, entries)
    if args.command == 'compdb':
        return 0
    paths = [path for path in tracked_sources() if path.is_relative_to(BUILD_ROOT)]
    if ctags := shutil.which('ctags'):
        if status := invoke([ctags, '-f', 'tags', *paths], cwd=BUILD_ROOT):
            return status
    else:
        print('=> tags: skipped, ctags not found')
    if cscope := shutil.which('cscope'):
        names = ''.join(f'{path.relative_to(BUILD_ROOT)}\n' for path in paths)
        (BUILD_ROOT / 'cscope.files').write_text(names)
        return invoke([cscope, '-bkqu', '-i', 'cscope.files'], cwd=BUILD_ROOT)
    print('=> cscope: skipped, cscope not found')
    return 0


def analyze_sources(args):
    path, entries = database(args)
    analysis_dir = path.parent / f'{args.mode}-compdb'
    write_database(analysis_dir / 'compile_commands.json', entries)
    compiled = list(
        dict.fromkeys(
            Path(item['directory']) / item['file']
            for item in entries
            if item['file'].endswith('.c')
        )
    )
    if args.command == 'tidy':
        options = ['--extra-arg=-Wno-language-extension-token']
        if not (ROOT / '.clang-tidy').exists():
            options.append(
                '--checks=clang-analyzer-*,clang-diagnostic-*,'
                '-clang-analyzer-security.insecureAPI.DeprecatedOrUnsafeBufferHandling'
            )
        return invoke(
            [tool('clang-tidy'), '-p', analysis_dir, '--quiet', *options, *compiled], cwd=ROOT
        )
    if args.command == 'unused':
        for entry in entries:
            source = Path(entry['directory']) / entry['file']
            if source.suffix != '.c':
                continue
            words = entry.get('arguments') or shlex.split(entry['command'])
            keep = []
            take_next = False
            for word in words[1:]:
                if take_next:
                    keep.append(word)
                    take_next = False
                elif word in ('-I', '-isystem') or word.startswith('-Xmicrosoft-'):
                    keep.append(word)
                    take_next = True
                elif word.startswith(
                    (
                        '--target=',
                        '--sysroot=',
                        '-std=',
                        '-march=',
                        '-mabi=',
                        '-D',
                        '-U',
                        '-I',
                        '-isystem',
                    )
                ):
                    keep.append(word)
            result = invoke(
                [
                    tool('clang'),
                    '-fsyntax-only',
                    *keep,
                    '-Wno-everything',
                    '-Wunused',
                    '-Wunused-parameter',
                    '-Wunused-macros',
                    source,
                ],
                cwd=entry['directory'],
            )
            if result:
                return result
        if cppcheck := shutil.which('cppcheck'):
            return invoke([cppcheck, '--enable=unusedFunction', '--quiet', *compiled], cwd=ROOT)
        return 0

    headers = []
    source_dirs = {p.parent for p in tracked_sources() if p.suffix == '.c'}
    compiled_dirs = {p.parent for p in compiled}
    for path in tracked_sources():
        if path.suffix == '.h' and (path.parent not in source_dirs or path.parent in compiled_dirs):
            headers.append(path)
    clangd = tool('clangd')
    failed = False
    for file in (*compiled, *headers):
        command = [clangd, f'--compile-commands-dir={analysis_dir}', f'--check={file}']
        result = subprocess.run(command, cwd=ROOT, capture_output=True, text=True, check=False)
        errors = [
            line
            for line in result.stderr.splitlines()
            if re.match(r'E\[', line)
            and 'tweak:' not in line
            and 'Failed to resolve URI' not in line
        ]
        if errors or (result.returncode and not re.search(r'^E\[', result.stderr, re.M)):
            print(f'{file}:\n' + '\n'.join(errors or [result.stderr]), file=sys.stderr)
            failed = True
    return int(failed)


def inspect_binaries(args):
    if not re.fullmatch(r'[a-z0-9_]+-[a-z0-9_]+-(gcc|clang)', args.preset):
        raise ValueError(f'invalid target preset: {args.preset}')
    build_dir = BUILD_ROOT / 'build' / args.preset
    if args.command == 'info':
        return invoke([sys.executable, ROOT / 'scripts' / 'target-info.py', build_dir, args.mode])
    compiler = cache(args.preset).get('CMAKE_C_COMPILER')
    if not compiler:
        build_manifest = BUILD_ROOT / 'bin' / args.preset / args.mode / 'programs.json'
        if build_manifest.is_file():
            compiler = json.loads(build_manifest.read_text()).get('compiler')
    name = FAMILY_SUFFIX[args.preset.rsplit('-', 1)[-1]]
    objdump = companion(compiler, name) or tool(name)
    directory = BUILD_ROOT / 'bin' / args.preset / args.mode
    manifest = directory / 'programs.json'
    entries = json.loads(manifest.read_text())['programs']
    for entry in entries:
        file = directory / (entry['path'] + ('.exe' if '-windows-' in args.preset else ''))
        if not file.is_file():
            continue
        output = file.with_suffix(file.suffix + '.disasm')
        with output.open('w') as contents:
            if status := invoke([objdump, '-d', '--source', file], stdout=contents):
                return status
        print(f'=> {output}')
    return 0


VS_LAUNCH_ARCHES = {
    'riscv/rv64': ('riscv64-linux-gcc', 'riscv:rv64', '/usr/riscv64-linux-gnu'),
    'aarch64': ('aarch64-linux-gcc', 'aarch64', '/usr/aarch64-linux-gnu'),
}


def generate_vs_launch(args):
    definition = ROOT / 'CMakeLists.txt'
    if not definition.is_file():
        raise ValueError(f'missing {definition}')
    remote_root = args.remote_root or f'~/.vs/{ROOT.name}'
    if remote_root.startswith('~/'):
        wsl = shutil.which('wsl')
        if wsl:
            cmd = [wsl]
            if args.wsl_distro:
                cmd += ['-d', args.wsl_distro]
            probe = subprocess.run(
                [*cmd, '-e', 'sh', '-c', 'printf "%s" "$HOME"'],
                capture_output=True,
                text=True,
                check=False,
            )
            if probe.returncode == 0 and probe.stdout.startswith('/'):
                remote_root = f'{probe.stdout}/{remote_root[2:]}'
    configs = []
    for file, name in re.findall(
        r'^add_program\(([^\s)]+)(?:\s+NAME\s+([^\s)]+))?',
        definition.read_text(),
        re.MULTILINE,
    ):
        program_rel = name or Path(file).with_suffix('').as_posix()
        for prefix, (preset, gdb_arch, sysroot) in VS_LAUNCH_ARCHES.items():
            if not program_rel.startswith(f'{prefix}/'):
                continue
            binary = f'{remote_root}/bin/{preset}/{args.mode}/{program_rel}'
            target_name = Path(program_rel).name
            configs.append(
                {
                    'type': 'cppgdb',
                    'name': f'QEMU {prefix} ({program_rel} :{args.port})',
                    'project': 'CMakeLists.txt',
                    'projectTarget': f'{target_name} ({binary})',
                    'MIMode': 'gdb',
                    'miDebuggerPath': args.gdb,
                    'miDebuggerServerAddress': f'127.0.0.1:{args.port}',
                    'debugServerPath': '/usr/bin/python3',
                    'debugServerArgs': (
                        f'{remote_root}/scripts/run.py --qemu-user --gdb-port {args.port} {binary}'
                    ),
                    'serverStarted': rf'awaiting GDB or LLDB at 127\.0\.0\.1:{args.port}',
                    'filterStdout': True,
                    'program': binary,
                    'cwd': str(Path(binary).parent).replace('\\', '/'),
                    'setupCommands': [
                        {
                            'text': f'set architecture {gdb_arch}',
                            'description': f'Select {gdb_arch} target architecture',
                            'ignoreFailures': False,
                        },
                        {
                            'text': f'set sysroot {sysroot}',
                            'description': f'Use {sysroot} for shared libraries',
                            'ignoreFailures': True,
                        },
                        {
                            'text': '-enable-pretty-printing',
                            'description': 'Enable pretty printing',
                            'ignoreFailures': True,
                        },
                    ],
                }
            )
            break
    output = ROOT / '.vs' / 'launch.vs.json'
    output.parent.mkdir(parents=True, exist_ok=True)
    payload = {'version': '0.2.1', 'defaults': {}, 'configurations': configs}
    output.write_text(json.dumps(payload, indent=2) + '\n')
    print(f'=> {len(configs)} Visual Studio QEMU launch configurations in {output}')
    return 0


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    actions = parser.add_subparsers(dest='command', required=True)
    for name, caption in (
        ('list', 'list declared programs'),
        ('clean-index', 'remove the editor index files'),
        ('audit', 'audit existing ELF binaries'),
        ('format', 'format tracked C sources and headers in place'),
        ('format-check', 'check C source formatting'),
        ('check-asm', 'check assembly conventions'),
        ('check-column-limit', 'check line widths'),
        ('check-agents', 'check agent document parity'),
    ):
        if name == 'check-asm' and not (ROOT / 'scripts/check-asm.py').is_file():
            continue
        action = actions.add_parser(name, help=caption)
        if name == 'check-column-limit':
            action.add_argument('--limit', type=int, default=100, help='maximum display columns')
    for name in ('index', 'compdb', 'tidy', 'clangd-check', 'unused', 'info', 'disasm'):
        if name == 'info' and not (ROOT / 'scripts/target-info.py').is_file():
            continue
        action = actions.add_parser(name, help=f'{name} using an existing build')
        action.add_argument('--preset', required=name in ('info', 'disasm'))
        action.add_argument('--mode', choices=('debug', 'sanitize', 'release'), default='debug')
        action.add_argument('--merge', action='store_true', help='include other existing databases')
    vs_launch = actions.add_parser(
        'vs-launch', help='generate .vs/launch.vs.json QEMU attach configs from CMakeLists.txt'
    )
    vs_launch.add_argument('--mode', choices=('debug', 'sanitize', 'release'), default='debug')
    vs_launch.add_argument('--port', type=int, default=1234, help='QEMU GDB server port')
    vs_launch.add_argument('--gdb', default='/usr/bin/gdb', help='GDB path inside WSL2')
    vs_launch.add_argument('--wsl-distro', help='WSL2 distribution name for resolving $HOME')
    vs_launch.add_argument('--remote-root', help='WSL2 repository root (default: ~/.vs/<repo>)')
    complete(parser)
    args = parser.parse_args()
    try:
        if args.command == 'list':
            definition = ROOT / (
                'CMakeLists.txt' if (ROOT / 'CMakeLists.txt').is_file() else 'Makefile'
            )
            if definition.name == 'Makefile':
                programs = set()
                for manifest in (BUILD_ROOT / 'bin').glob('*/*/programs.json'):
                    programs.update(p['path'] for p in json.loads(manifest.read_text())['programs'])
                if not programs:
                    raise ValueError(
                        'build a configuration first to list programs from its manifest'
                    )
                print('\n'.join(sorted(programs)))
                return 0
            for file, name in re.findall(
                r'^add_program\(([^\s)]+)(?:\s+NAME\s+([^\s)]+))?',
                definition.read_text(),
                re.MULTILINE,
            ):
                print(name or Path(file).with_suffix('').as_posix())
            return 0
        if args.command == 'clean-index':
            for name in TOOL_FILES:
                (BUILD_ROOT / name).unlink(missing_ok=True)
            return 0
        if args.command == 'audit':
            return invoke([sys.executable, ROOT / 'scripts' / 'audit-binaries.py'], cwd=BUILD_ROOT)
        if args.command in ('index', 'compdb'):
            return generate_index(args)
        if args.command in ('tidy', 'clangd-check', 'unused'):
            return analyze_sources(args)
        if args.command in ('info', 'disasm'):
            return inspect_binaries(args)
        if args.command == 'vs-launch':
            return generate_vs_launch(args)
        return check_sources(args)
    except (OSError, ValueError, KeyError, subprocess.CalledProcessError) as error:
        print(f'error: {error}', file=sys.stderr)
        return 1


if __name__ == '__main__':
    sys.exit(main())
