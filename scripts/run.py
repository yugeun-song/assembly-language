#!/usr/bin/env python3
"""Run and debug built user-mode, bare-metal, and full-system binaries."""

# PYTHON_ARGCOMPLETE_OK

import argparse
import json
import os
import platform
import re
import shlex
import shutil
import stat
import struct
import subprocess
import sys
import tempfile
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
BUILD_ROOT = ROOT / 'linux' if (ROOT / 'linux' / 'build.mk').is_file() else ROOT
ARCHES = ('x86_64', 'aarch64', 'riscv32', 'riscv64')
MODES = ('debug', 'sanitize', 'release')
HOST_ARCH = {'amd64': 'x86_64', 'arm64': 'aarch64'}.get(
    platform.machine().lower(), platform.machine().lower()
)
HOST_OS = {'Darwin': 'macos'}.get(platform.system(), platform.system().lower())
ELF_TARGETS = {(2, 62): 'x86_64', (2, 183): 'aarch64', (1, 243): 'riscv32', (2, 243): 'riscv64'}
PT_INTERP = 3
PT_NOTE = 4
BARE_MODE_NAMES = {1: 'kernel', 2: 'hypervisor', 3: 'secure', 4: 'machine', 5: 'user'}
BARE_MODE_ALIASES = {
    'kernel': 'kernel',
    'ring0': 'kernel',
    'el1': 'kernel',
    's': 'kernel',
    'hypervisor': 'hypervisor',
    'el2': 'hypervisor',
    'hs': 'hypervisor',
    'secure': 'secure',
    'el3': 'secure',
    'machine': 'machine',
    'm': 'machine',
    'user': 'user',
    'ring3': 'user',
    'el0': 'user',
    'u': 'user',
}


def complete(parser):
    if '_ARGCOMPLETE' in os.environ:
        import argcomplete

        argcomplete.autocomplete(parser)


def file_path(value):
    path = Path(value).resolve()
    if not path.is_file():
        raise ValueError(f'file does not exist: {path}')
    return path


def tool(name, *alternatives):
    for candidate in (name, *alternatives):
        if path := shutil.which(candidate):
            return path
    raise ValueError(f'cannot find {name}; install it or supply its path')


def print_command(command):
    display = subprocess.list2cmdline if os.name == 'nt' else shlex.join
    print(f'=> {display([str(word) for word in command])}', flush=True)


def invoke(command, **kwargs):
    print_command(command)
    status = subprocess.run(command, **kwargs).returncode
    if status < 0:
        print(f'error: {command[0]} was terminated by signal {-status}', file=sys.stderr)
        return 128 - status
    return status


def _align4(value):
    return (value + 3) & ~3


def inspect_elf(path):
    """Inspect ELF headers, PT_INTERP, and PT_NOTE without relying on file paths."""
    with path.open('rb') as binary:
        ehdr = binary.read(64)
        if len(ehdr) < 52 or not ehdr.startswith(b'\x7fELF'):
            raise ValueError(f'invalid argument: not an ELF binary: {path}')
        ei_class = ehdr[4]
        ei_data = ehdr[5]
        if ei_class not in (1, 2) or ei_data not in (1, 2):
            raise ValueError(f'invalid argument: unsupported ELF header: {path}')
        endian = '<' if ei_data == 1 else '>'
        e_machine = struct.unpack_from(f'{endian}H', ehdr, 18)[0]
        arch = ELF_TARGETS.get((ei_class, e_machine))
        if not arch:
            raise ValueError(
                f'invalid argument: unsupported ELF machine ({ei_class}, {e_machine}): {path}'
            )
        if ei_class == 1:
            e_phoff = struct.unpack_from(f'{endian}I', ehdr, 28)[0]
            e_phentsize, e_phnum = struct.unpack_from(f'{endian}HH', ehdr, 42)
        else:
            if len(ehdr) < 64:
                raise ValueError(f'invalid argument: truncated ELF64 header: {path}')
            e_phoff = struct.unpack_from(f'{endian}Q', ehdr, 32)[0]
            e_phentsize, e_phnum = struct.unpack_from(f'{endian}HH', ehdr, 54)

        has_interp = False
        is_bare = False
        bare_mode = None

        if e_phoff and e_phnum and e_phentsize:
            binary.seek(e_phoff)
            ph_data = binary.read(e_phentsize * e_phnum)
            for idx in range(e_phnum):
                off = idx * e_phentsize
                if off + e_phentsize > len(ph_data):
                    break
                p_type = struct.unpack_from(f'{endian}I', ph_data, off)[0]
                if p_type == PT_INTERP:
                    has_interp = True
                elif p_type == PT_NOTE:
                    if ei_class == 1:
                        p_offset, _, _, p_filesz = struct.unpack_from(
                            f'{endian}IIII', ph_data, off + 4
                        )
                    else:
                        p_offset, _, _, p_filesz = struct.unpack_from(
                            f'{endian}QQQQ', ph_data, off + 8
                        )
                    binary.seek(p_offset)
                    note_blob = binary.read(p_filesz)
                    pos = 0
                    while pos + 12 <= len(note_blob):
                        namesz, descsz, n_type = struct.unpack_from(f'{endian}III', note_blob, pos)
                        pos += 12
                        name_end = pos + _align4(namesz)
                        desc_end = name_end + _align4(descsz)
                        if desc_end > len(note_blob):
                            break
                        name = note_blob[pos : pos + namesz].rstrip(b'\x00')
                        desc = note_blob[name_end : name_end + descsz]
                        pos = desc_end
                        if name == b'BARE' and n_type == 1:
                            is_bare = True
                            if len(desc) >= 4:
                                mode_id = struct.unpack_from(f'{endian}I', desc, 0)[0]
                                bare_mode = BARE_MODE_NAMES.get(mode_id)
                        elif name == b'Xen' and n_type == 18:
                            is_bare = True

    if has_interp and is_bare:
        raise ValueError(f'invalid argument: ELF has both PT_INTERP and bare-metal note: {path}')

    return {
        'arch': arch,
        'kind': 'bare' if is_bare else 'user',
        'bare_mode': bare_mode,
        'dynamic': has_interp,
    }


def find_sysroot(arch, explicit=None):
    if explicit:
        return explicit
    for candidate in (
        f'/usr/{arch}-linux-gnu',
        f'/usr/{arch}-linux-musl',
    ):
        if Path(candidate).is_dir():
            return candidate
    return None


def socket_path(value):
    path = Path(value).resolve()
    if not path.parent.is_dir():
        raise ValueError(f'debugger socket directory does not exist: {path.parent}')
    if path.exists():
        raise ValueError(f'debugger socket already exists: {path}')
    return path


def select_debugger(explicit, arch, remote):
    if explicit:
        client = tool(explicit)
        kind = Path(client).stem.lower()
        if 'lldb' in kind:
            return client, 'lldb'
        if 'gdb' in kind:
            return client, 'gdb'
        raise ValueError(f'expected GDB or LLDB, got {explicit}')
    if remote:
        return tool('gdb-multiarch', f'{arch}-linux-gnu-gdb', 'gdb'), 'gdb'
    return tool('gdb', 'lldb'), 'gdb'


def remote_client(client, kind, arch, executable, endpoint, sysroot=None, qemu_user=False):
    if kind == 'gdb':
        cmd = [client]
        if sysroot:
            cmd += ['-ex', f'set sysroot {sysroot}']
        cmd += ['-ex', f'target remote {endpoint}', str(executable)]
        return cmd
    before = (
        [
            '-O',
            f'settings set platform.plugin.qemu-user.architecture {arch}',
            '-O',
            'platform select qemu-user',
        ]
        if qemu_user
        else []
    )
    address = f'unix-connect://{endpoint}' if endpoint.startswith('/') else f'connect://{endpoint}'
    cmd = [client, *before, '--file', str(executable)]
    if sysroot:
        cmd += ['-o', f'target modules search-paths add / "{sysroot}"']
    return cmd + ['-o', f'process connect -p gdb-remote "{address}"']


def debug_with_qemu_user(prefix, command, client, kind, arch, executable, sysroot):
    with tempfile.TemporaryDirectory(prefix='qemu-debug-') as directory:
        path = Path(directory) / 'guest.sock'
        qemu = [*prefix, '-g', str(path), *command]
        print_command(qemu)
        with subprocess.Popen(qemu) as process:
            try:
                deadline = time.monotonic() + 10
                while time.monotonic() < deadline and process.poll() is None:
                    if path.exists() and stat.S_ISSOCK(path.stat().st_mode):
                        return invoke(
                            remote_client(
                                client,
                                kind,
                                arch,
                                executable,
                                str(path),
                                sysroot,
                                qemu_user=True,
                            )
                        )
                    time.sleep(0.05)
                raise ValueError(f'QEMU did not open its debugger socket: {path}')
            finally:
                if process.poll() is None:
                    process.terminate()
                    try:
                        process.wait(timeout=3)
                    except subprocess.TimeoutExpired:
                        process.kill()


def run_user(args):
    executable = file_path(args.target)
    info = inspect_elf(executable)
    if info['kind'] != 'user':
        raise ValueError(
            f'invalid argument: {executable} is a bare-metal ELF; pass --bare to boot it'
        )
    arch = info['arch']
    if args.arch and args.arch != arch:
        raise ValueError(f'invalid argument: {executable} is {arch}, not {args.arch}')

    use_qemu = args.qemu_user or bool(args.socket) or (arch != HOST_ARCH)
    if args.native and arch != HOST_ARCH:
        raise ValueError(
            f'invalid argument: {executable} is {arch}, cannot run natively on {HOST_ARCH}; '
            'pass --qemu-user'
        )
    if args.native:
        use_qemu = False

    sysroot = None
    prefix = []
    if use_qemu:
        if HOST_OS != 'linux':
            raise ValueError(f'QEMU user mode requires a Linux host, got {HOST_OS}')
        prefix = [tool(f'qemu-{arch}', f'qemu-{arch}-static'), '-cpu', args.cpu or 'max']
        if info['dynamic'] or args.sysroot:
            sysroot = find_sysroot(arch, args.sysroot)
            if sysroot:
                prefix += ['-L', sysroot]

    command = [str(executable), *args.program_args]
    if not args.debug:
        return invoke([*prefix, *command])

    if args.connect:
        client, kind = select_debugger(args.debugger, arch, remote=True)
        return invoke(
            remote_client(client, kind, arch, executable, args.connect, sysroot, qemu_user=use_qemu)
        )
    if args.socket:
        endpoint = socket_path(args.socket)
        print(f'=> awaiting GDB or LLDB at {endpoint}', flush=True)
        return invoke([*prefix, '-g', str(endpoint), *command])

    client, kind = select_debugger(args.debugger, arch, remote=bool(prefix))
    if prefix:
        return debug_with_qemu_user(prefix, command, client, kind, arch, executable, sysroot)
    option = '--args' if kind == 'gdb' else '--'
    return invoke([client, option, *command])


BARE_BOARDS_PATH = ROOT / 'common' / 'bare-metal' / 'boards.json'


def load_bare_board(arch):
    data = json.loads(BARE_BOARDS_PATH.read_text())
    return data['boards'][arch]


def build_system_command(args, image=None, arch=None, bare=False, bare_mode='kernel'):
    accel_hosts = {'kvm': 'linux', 'hvf': 'macos', 'whpx': 'windows'}
    if args.accel in accel_hosts and (HOST_OS, HOST_ARCH) != (accel_hosts[args.accel], arch):
        raise ValueError(f'{args.accel} needs a matching {arch} {accel_hosts[args.accel]} host')
    board = load_bare_board(arch) if bare else None
    cpu = args.cpu or {'kvm': 'host', 'hvf': 'host'}.get(args.accel, 'max')
    machine = (
        board['machine'] if bare else (args.machine or ('q35' if arch == 'x86_64' else 'virt'))
    )
    memory = args.memory or (board['default_memory'] if bare else '512M')
    virt = (bare_mode == 'hypervisor') if bare else args.virtualization
    secure = (bare_mode == 'secure') if bare else False
    machine_mode = (bare_mode == 'machine') if bare else False

    if secure and bare:
        if arch != 'aarch64' or args.accel != 'tcg':
            raise ValueError('secure (EL3) mode requires TCG and an AArch64 bare-metal ELF')
        machine += ',secure=on,virtualization=on'
    elif virt and arch == 'x86_64' and bare:
        if args.accel == 'tcg':
            cpu += ',svm=on,enforce=on'
        elif args.accel == 'kvm':
            features = Path('/proc/cpuinfo').read_text()
            extension = next(
                (
                    flag
                    for flag in ('vmx', 'svm')
                    if re.search(rf'^flags\s*:.*\b{flag}\b', features, re.M)
                ),
                None,
            )
            if not extension:
                raise ValueError('x86-64 hypervisor mode requires VMX or SVM from the KVM host')
            cpu += f',{extension}=on,enforce=on'
        else:
            raise ValueError('x86-64 hypervisor mode uses TCG with SVM or nested KVM')
    elif virt:
        if args.accel != 'tcg' or arch == 'x86_64':
            raise ValueError('--virtualization requires TCG and an AArch64 or RISC-V guest')
        if arch == 'aarch64':
            machine += ',virtualization=on'
        else:
            cpu += ',h=on'
    elif bare and arch.startswith('riscv') and args.accel == 'tcg':
        cpu += ',h=off'

    command = [
        tool(args.qemu or f'qemu-system-{arch}'),
        '-machine',
        machine,
        '-accel',
        args.accel,
        '-cpu',
        cpu,
        '-m',
        memory,
        '-no-reboot',
    ]
    if bare:
        command += ['-kernel', image]
    else:
        if (args.initrd or args.kernel_args is not None) and not args.kernel:
            raise ValueError('--initrd and --kernel-args require --kernel')
        for flag in ('kernel', 'initrd'):
            if value := getattr(args, flag):
                command += [f'-{flag}', file_path(value)]
        if args.kernel_args:
            command += ['-append', args.kernel_args]
        if args.disk:
            path = str(file_path(args.disk)).replace(',', ',,')
            interface = 'ide' if arch == 'x86_64' else 'virtio'
            command += ['-snapshot', '-drive', f'file={path},format=raw,if={interface}']
    firmware = None if bare else args.firmware
    if bare and machine_mode and arch.startswith('riscv'):
        command += ['-bios', 'none']
    elif firmware or arch.startswith('riscv'):
        command += ['-bios', file_path(firmware) if firmware else 'default']
    return command


def run_bare(args):
    image = file_path(args.target)
    info = inspect_elf(image)
    if info['kind'] != 'bare':
        raise ValueError(
            f'invalid argument: {image} is a user-mode ELF, not a bare-metal image; omit --bare'
        )
    arch = info['arch']
    if args.arch and args.arch != arch:
        raise ValueError(f'invalid argument: {image} is {arch}, not {args.arch}')
    req_mode = BARE_MODE_ALIASES[args.mode] if args.mode else None
    if req_mode and info['bare_mode'] and req_mode != info['bare_mode']:
        raise ValueError(
            f'invalid argument: {image} was built for {info["bare_mode"]} mode, not {args.mode}'
        )
    bare_mode = req_mode or info['bare_mode'] or 'kernel'
    command = build_system_command(args, image=image, arch=arch, bare=True, bare_mode=bare_mode)

    if args.debug and not args.socket and not args.gdb_port:
        client, kind = select_debugger(args.debugger, arch, remote=True)
        with tempfile.TemporaryDirectory(prefix='qemu-bare-debug-') as directory:
            sock = Path(directory) / 'guest.sock'
            serial_log = Path(directory) / 'serial.log'
            qemu_cmd = [
                *command,
                '-S',
                '-gdb',
                f'unix:{sock},server=on,wait=off',
                '-nic',
                'none',
            ]
            if not args.graphics:
                qemu_cmd += ['-display', 'none', '-serial', f'file:{serial_log}']
            elif arch != 'x86_64':
                qemu_cmd += ['-device', 'virtio-gpu-pci']
            qemu_cmd += args.qemu_arg
            print_command(qemu_cmd)
            with subprocess.Popen(
                qemu_cmd,
                stdin=subprocess.DEVNULL,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.PIPE,
            ) as process:
                try:
                    deadline = time.monotonic() + 10
                    while time.monotonic() < deadline and process.poll() is None:
                        if sock.exists() and stat.S_ISSOCK(sock.stat().st_mode):
                            status = invoke(
                                remote_client(
                                    client,
                                    kind,
                                    arch,
                                    image,
                                    str(sock),
                                    sysroot=None,
                                    qemu_user=False,
                                )
                            )
                            if serial_log.is_file():
                                output = serial_log.read_text(errors='replace')
                                if output:
                                    print(output, end='', flush=True)
                            return status
                        time.sleep(0.05)
                    err = process.stderr.read().decode(errors='replace').strip()
                    raise ValueError(
                        f'QEMU did not open its debugger socket: {sock}'
                        + (f'\n{err}' if err else '')
                    )
                finally:
                    if process.poll() is None:
                        process.terminate()
                        try:
                            process.wait(timeout=3)
                        except subprocess.TimeoutExpired:
                            process.kill()

    if args.socket:
        endpoint = socket_path(args.socket)
        command += ['-S', '-gdb', f'unix:{endpoint},server=on,wait=off']
    elif args.gdb_port:
        command += ['-S', '-gdb', f'tcp:127.0.0.1:{args.gdb_port}']
    if not args.graphics:
        command += ['-nographic']
    elif arch != 'x86_64':
        command += ['-device', 'virtio-gpu-pci']
    command += ['-nic', 'none']
    return invoke([*command, *args.qemu_arg])


def run_system(args):
    arch = args.arch or args.target
    if arch not in ARCHES:
        raise ValueError(
            f'invalid argument: --system requires an architecture ({", ".join(ARCHES)})'
        )
    if not (args.kernel or args.disk):
        raise ValueError('invalid argument: --system needs --kernel or --disk')
    command = build_system_command(args, arch=arch, bare=False)
    if args.socket:
        endpoint = socket_path(args.socket)
        command += ['-S', '-gdb', f'unix:{endpoint},server=on,wait=off']
    elif args.gdb_port:
        command += ['-S', '-gdb', f'tcp:127.0.0.1:{args.gdb_port}']
    if not args.graphics:
        command += ['-nographic']
    elif arch != 'x86_64':
        command += ['-device', 'virtio-gpu-pci']
    if args.ssh_port:
        command += ['-nic', f'user,hostfwd=tcp:127.0.0.1:{args.ssh_port}-:22']
    else:
        command += ['-nic', 'none']
    return invoke([*command, *args.qemu_arg])


def run_tests(args):
    preset = args.test
    output = BUILD_ROOT / 'bin' / preset
    modes = [args.profile] if args.profile else MODES
    total = 0
    found_manifest = False
    for mode in modes:
        directory = output / mode
        manifest = directory / 'programs.json'
        if not manifest.is_file():
            if args.profile:
                raise ValueError(f'build {preset} {mode} first; missing {manifest}')
            print(f'=> {mode}: skipped, no build manifest', flush=True)
            continue
        found_manifest = True
        entries = json.loads(manifest.read_text())['programs']
        for entry in entries:
            name = entry['path']
            if not entry.get('test', True) or (args.filter and args.filter != name):
                continue
            path = directory / name
            if not path.is_file():
                raise ValueError(f'build {name} for {preset} {mode} first')
            info = inspect_elf(path)
            if info['kind'] != 'user':
                continue
            arch = info['arch']
            cmd = []
            if args.qemu_user or arch != HOST_ARCH:
                cmd = [tool(f'qemu-{arch}', f'qemu-{arch}-static'), '-cpu', args.cpu or 'max']
                if info['dynamic'] or args.sysroot:
                    sysroot = find_sysroot(arch, args.sysroot)
                    if sysroot:
                        cmd += ['-L', sysroot]
            cmd += [str(path), *entry.get('args', [])]
            print_command(cmd)
            result = subprocess.run(cmd)
            if result.returncode != entry.get('status', 0):
                expected = entry.get('status', 0)
                raise ValueError(
                    f'{mode}/{name}: exit status {result.returncode}, expected {expected}'
                )
            total += 1
    if not found_manifest:
        raise ValueError(f'build {preset} first; no test manifests found')
    print(f'=> {total} test runs passed')
    return 0


def tcp_port(value):
    port = int(value)
    if not 1 <= port <= 65535:
        raise argparse.ArgumentTypeError('port must be between 1 and 65535')
    return port


def parse_args(argv):
    parser = argparse.ArgumentParser(description=__doc__)
    mode_group = parser.add_mutually_exclusive_group()
    mode_group.add_argument(
        '--native',
        action='store_true',
        help='run a user-mode ELF directly on the host CPU (rejects cross-arch/bare-metal)',
    )
    mode_group.add_argument(
        '--qemu-user',
        action='store_true',
        help='run a user-mode ELF under QEMU user mode (rejects bare-metal ELFs)',
    )
    mode_group.add_argument(
        '--bare',
        action='store_true',
        help='boot a bare-metal ELF under qemu-system (rejects user-mode ELFs)',
    )
    mode_group.add_argument(
        '--system',
        action='store_true',
        help='boot a full-system QEMU guest (--kernel and/or --disk)',
    )
    mode_group.add_argument(
        '--test',
        metavar='PRESET',
        help='run registered user-mode programs from built manifests of PRESET',
    )

    parser.add_argument(
        'target',
        nargs='?',
        help='path to a built ELF binary (or architecture name with --system)',
    )
    parser.add_argument('--arch', choices=ARCHES, help='assert or select target architecture')
    parser.add_argument('--debug', action='store_true', help='attach GDB or LLDB')
    parser.add_argument('--debugger', help='debugger path (GDB or LLDB)')
    parser.add_argument(
        '--sysroot', help='guest Linux loader and library directory for QEMU user mode'
    )
    parser.add_argument('--cpu', help='QEMU CPU model (default: max)')

    # Bare-metal and full-system QEMU options
    parser.add_argument(
        '--mode',
        choices=tuple(BARE_MODE_ALIASES.keys()),
        help='bare-metal entry privilege/security level (inferred from ELF note if omitted)',
    )
    parser.add_argument('--qemu', help='QEMU system executable (default: qemu-system-ARCH)')
    parser.add_argument('--accel', choices=('tcg', 'kvm', 'hvf', 'whpx'), default='tcg')
    parser.add_argument(
        '--memory', default=None, help='guest memory (default: from boards.json or 512M)'
    )
    parser.add_argument('--graphics', action='store_true', help='open the QEMU display')
    parser.add_argument('--machine', help='QEMU board name (for --system)')
    parser.add_argument('--kernel', help='guest kernel image (for --system)')
    parser.add_argument('--disk', help='raw disk image (for --system)')
    parser.add_argument('--initrd', help='initial RAM disk (for --system)')
    parser.add_argument('--firmware', help='firmware image passed to -bios (for --system)')
    parser.add_argument('--kernel-args', help='guest kernel command line (for --system)')
    parser.add_argument('--ssh-port', type=tcp_port, help='forward loopback port to guest SSH')
    parser.add_argument(
        '--virtualization', action='store_true', help='enable EL2 or RISC-V H (--system)'
    )
    parser.add_argument(
        '--qemu-arg',
        action='append',
        default=[],
        help='extra QEMU word, repeatable (use --qemu-arg=-option)',
    )

    # Debugger connection options
    debug_conn = parser.add_mutually_exclusive_group()
    debug_conn.add_argument('--connect', help='connect debugger to an existing GDB endpoint')
    debug_conn.add_argument('--socket', help='pause QEMU and open a Unix GDB socket')
    debug_conn.add_argument('--gdb-port', type=tcp_port, help='pause QEMU on a loopback GDB port')

    # Test options
    parser.add_argument('--profile', choices=MODES, help='test one built configuration (--test)')
    parser.add_argument('--filter', help='test one program path in the manifest (--test)')

    complete(parser)
    end = argv.index('--') if '--' in argv else len(argv)
    args = parser.parse_args(argv[:end])
    args.program_args = argv[end + 1 :]
    if args.program_args and (args.bare or args.system or args.test):
        parser.error('program arguments after -- apply only to user-mode runs')
    if not args.test and not args.system and not args.target:
        parser.error('missing target ELF path')
    return args


def main():
    args = parse_args(sys.argv[1:])
    try:
        if args.test:
            return run_tests(args)
        if args.system:
            return run_system(args)
        if args.bare:
            return run_bare(args)
        return run_user(args)
    except (OSError, ValueError, KeyError) as error:
        print(f'error: {error}', file=sys.stderr)
        return 1
    except KeyboardInterrupt:
        return 130


if __name__ == '__main__':
    sys.exit(main())
