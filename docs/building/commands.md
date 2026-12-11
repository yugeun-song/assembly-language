# Build and run

## Tools

- **Required tools**: CMake (`>= 3.21`), Ninja, and a host compiler (`gcc` or `clang` on Linux; base `clang` on FreeBSD/OpenBSD; base `gcc` on NetBSD; GNU-driver `clang` on Windows).
- **Cross toolchains**: a GCC toolchain for the target, or Clang with a matching target triple, sysroot and linker. Set `CC` or `SYSROOT` to use a toolchain outside the default search paths.
- **Optional tools**: `qemu-user`, `qemu-system-*`, GDB, LLDB, `llvm-objdump` / `objdump`, `llvm-readelf` / `readelf`, `clang-format`, `clang-tidy`, `clangd`, `cppcheck`, `ctags`, `cscope`, `python3` and `podman`.

## Usage

```bash
./build.sh [command ...] [preset] [PROFILE=debug|sanitize|release] [SANITIZE=<list>] [SYSROOT=<dir>]
./build.ps1 [command ...] [preset] [PROFILE=debug|sanitize|release] [SANITIZE=<list>] [SYSROOT=<dir>]
cmake -P build.cmake -- [command ...] [preset] [PROFILE=debug|sanitize|release] [SANITIZE=<list>] [SYSROOT=<dir>]
```

### Build types

All C units compile as GNU11 (`-std=gnu11`) with `-Wall -Wextra -pedantic -Wshadow -Wno-unused-parameter -Wformat -Werror=format-security`. `cmake/flags.cmake` probes every flag under `-Werror` (link flags under `-Wl,--fatal-warnings`) and drops unsupported ones.

- **Debug**: `-O0 -ggdb3 -fdebug-macro -fno-builtin -fno-inline -fno-omit-frame-pointer -mno-omit-leaf-frame-pointer -fno-optimize-sibling-calls -fasynchronous-unwind-tables -fno-eliminate-unused-debug-types -fkeep-* -grecord-gcc-switches -ffp-contract=off -mno-relax -fno-pie`, with default hardening disabled (`-fno-stack-protector -fno-stack-clash-protection -fcf-protection=none -mbranch-protection=none -fno-ret-protector -U_FORTIFY_SOURCE`), `-Wa,-L` for ELF assembly sources, linked `-no-pie -rdynamic -Wl,--build-id -Wl,--discard-none`.
- **Sanitize**: Debug plus `-fsanitize=<SANITIZE> -fno-sanitize-recover=all` (`address,undefined` by default). Sanitizers instrument C code only (`.S`/`.s` and inline `asm` are unchecked); default freestanding targets pass `-fno-sanitize=all`. Cross toolchains without sanitizer runtimes skip Sanitize with a note.
- **Release**: `-O2 -g -fexceptions -fasynchronous-unwind-tables -fstack-protector-strong -fstack-clash-protection -fno-omit-frame-pointer -mno-omit-leaf-frame-pointer -fcf-protection=full -mbranch-protection=standard -U_FORTIFY_SOURCE -D_FORTIFY_SOURCE=3 -DNDEBUG -fPIE`, linked `-pie -Wl,-z,relro -Wl,-z,now -Wl,-z,noexecstack -Wl,-z,pack-relative-relocs -Wl,--as-needed -Wl,--build-id`, with LTO (`-DENABLE_LTO=OFF` disables LTO).

`.S` and `.s` files receive the config flags without C-only `-fkeep-*`, `-fno-builtin`, or `-ffp-contract`. Programs build freestanding static binaries (`-ffreestanding -nostdlib -static`) by default; `STDLIB` opts a target into the C runtime and platform `libc` (use it only when a target requires `glibc`/`stdlib`). `OPTIMIZED` adds `-O2` in all modes, and `NO_GPROF` omits `-pg` on `STDLIB` targets.

### Commands

| Command | Effect |
|---|---|
| `all`, `debug`, `sanitize`, `release` | configure `build/<preset>/` and build into `bin/<preset>/<mode>/` |
| `bare-build` | compile C or assembly into a bootable ELF with debug symbols |
| `check` | build Debug, Release, and Sanitize when the toolchain can link sanitizer runtimes |
| `doctor` | verify the compiler, build tools and SDK |
| `clean`, `distclean`, `help` | remove build outputs or show host presets |

Run `python3 scripts/run.py --help` for user-mode (`--native` / `--qemu-user`),
`--bare`, `--system`, `--debug`, and `--test` options. These commands open files from an existing build. Use
`python3 scripts/tools.py --help` for `list`, `audit`, `info`, `disasm`, editor indexes,
formatting and static checks.

A wrong argument ends with one `error:` line, and a failed configure or build ends with a `=> cause:` block of its first error lines. CMake versions before 3.29 also print a call stack for script errors.

On Windows, `WSL` runs the build in a Linux distribution with a copy of the sources.
On Linux, `CONTAINER[=debian|fedora|alpine|<image>]` and `CONTAINER_ARCH=<arch>` run the
commands in a container. Each copy keeps its own build products for incremental builds and
restores executable permissions from the Git index.
Use `./build.ps1 -h WSL` or `./build.sh -h CONTAINER` for the paths inside that environment.
[Upstream build driver](https://github.com/yugeun-song/c-programming/blob/71d1cb82e770e696935028cabf3c449417e6a2ae/README.md#build-and-run).

### Native selection and cross-build checks

Without a preset, `build.sh` or `build.ps1` matches the host architecture and OS
to the target reported by its default compiler. POSIX hosts use `CC` from the
environment or the system `cc`. Windows uses GNU-driver Clang when `CC` is unset.
If no native preset matches, the driver reports the reason and exits unsuccessfully.

A named preset selects the requested architecture, OS, and compiler family. The
driver checks those properties against the compiler's reported target. CMake
runs its normal compiler checks, then the project builds the selected sources.
The compiler and linker reports identify any missing tools, headers or libraries.
Use `./build.sh -h` for registered presets or `./build.sh doctor <preset>` to test
the build toolchain and SDK.

`CC=<compiler>` on the command line can also name the target directly. `TRIPLE=`
selects the Clang target. When a preset accompanies either override, the compiler
must still produce the target named by that preset.

## External runners

The launcher receives the executable path and its arguments. An external VM
launcher must make the file available inside the guest.

```sh
./build.sh debug x86_64-windows-clang SYSROOT="$WINDOWS_SDK" TARGET=x86_64/abi/standalone_main
wine bin/x86_64-windows-clang/debug/x86_64/abi/standalone_main.exe
```

See [QEMU user mode](../qemu/user-mode.md) and [full-system QEMU](../qemu/system-mode.md) for emulated runs.

## Verification

Build all supported profiles and test the resulting artifacts. Use the preset
printed by the build in the test command.

```bash
./build.sh check x86_64-linux-gcc &&
  python3 scripts/run.py --test x86_64-linux-gcc
python3 scripts/tools.py format-check
python3 scripts/tools.py check-asm
python3 scripts/tools.py audit
```

Multi-target verification scripts under `scripts/`:

- `./scripts/probe-targets.sh`: probes OS, architecture and ISA combinations with Clang.
- `./scripts/verify-targets.sh`: runs available Linux presets, the x86_64 and common examples under Wine UCRT, and BSD assembly object checks.
- `./scripts/verify-bsd-kvm.sh`: links against FreeBSD/NetBSD/OpenBSD libc and runs on FreeBSD under QEMU/KVM.
