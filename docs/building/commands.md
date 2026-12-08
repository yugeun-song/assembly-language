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

- **Debug**: `-O0 -ggdb3 -fdebug-macro -fno-builtin -fno-inline -fno-omit-frame-pointer -mno-omit-leaf-frame-pointer -fno-optimize-sibling-calls -fasynchronous-unwind-tables -fno-eliminate-unused-debug-types -fkeep-* -grecord-gcc-switches -ffp-contract=off -mno-relax -fno-pie -pg`, with default hardening disabled (`-fno-stack-protector -fno-stack-clash-protection -fcf-protection=none -mbranch-protection=none -fno-ret-protector -U_FORTIFY_SOURCE`), linked `-no-pie -rdynamic -Wl,--build-id`.
- **Sanitize**: Debug plus `-fsanitize=<SANITIZE> -fno-sanitize-recover=all` (`address,undefined` by default). Sanitizers instrument C code only (`.S` and inline `asm` are unchecked); `NOSTDLIB` targets pass `-fno-sanitize=all`. Cross toolchains without sanitizer runtimes skip Sanitize with a note.
- **Release**: `-O2 -g -fexceptions -fasynchronous-unwind-tables -fstack-protector-strong -fstack-clash-protection -fno-omit-frame-pointer -mno-omit-leaf-frame-pointer -fcf-protection=full -mbranch-protection=standard -U_FORTIFY_SOURCE -D_FORTIFY_SOURCE=3 -DNDEBUG -fPIE`, linked `-pie -Wl,-z,relro -Wl,-z,now -Wl,-z,noexecstack -Wl,-z,pack-relative-relocs -Wl,--as-needed -Wl,--build-id`, with LTO (`-DENABLE_LTO=OFF` disables LTO).

`.S` files receive the config flags without C-only `-fkeep-*`, `-fno-builtin`, or `-ffp-contract`. `OPTIMIZED` adds `-O2` in all modes, `NO_GPROF` omits `-pg`, and `NOSTDLIB` builds freestanding static binaries (`-ffreestanding -nostdlib -static`).

### Commands

| Command | Effect |
|---|---|
| `all`, `debug`, `sanitize`, `release` | configure `build/<preset>/` and build into `bin/<preset>/<mode>/` |
| `run`, `debugger` | build `TARGET` in the `PROFILE` mode, then run it, start GDB or LLDB, or wait for an external debugger on `GDB_SOCKET` |
| `qemu-system` | boot a guest kernel, hypervisor, or raw disk with TCG or a host accelerator and optionally wait for a debugger |
| `bare-build` | compile and link C or assembly into a bootable ELF with debug symbols |
| `bare-run` | boot an existing bare-metal ELF at kernel or hypervisor privilege. See [Bare-metal QEMU](../qemu/bare-metal.md). |
| `check` | build every linkable mode and run `ctest` (natively or via `qemu-<arch> -cpu max -L <sysroot>`); a test that a signal kills gets its signal and a gdb backtrace |
| `audit` | verify ELF binaries against `programs.json` (`scripts/audit-binaries.py`) |
| `info` | print target triple, probed flags, libc, and ISA macros (`scripts/target-info.py`) |
| `disasm` | disassemble `bin/<preset>/<profile>/` binaries into `.disasm` files |
| `index`, `compdb`, `clean-index` | generate/remove `compile_commands.json` (merged across configured arches, GCC-only flags stripped), `tags`, and `cscope.out` |
| `format`, `format-check` | format or check `.c` and `.h` files with `clang-format` |
| `check-column-limit`, `check-asm`, `check-agents` | check 100-column limit, inline/`.S` assembly rules, and agent file parity |
| `unused`, `tidy`, `clangd-check` | run unused checks, `clang-tidy`, and `clangd --check` |
| `doctor` | what the host has and lacks to build, run, and debug a preset, with install commands |
| `clean`, `distclean`, `list`, `help` | clean outputs, list programs, or show host presets |

A wrong argument ends with one `error:` line, and a failed configure or build ends with a `=> cause:` block of its first error lines. CMake versions before 3.29 also print a call stack for script errors.

On Windows, `WSL` runs the build in a Linux distribution with a copy of the sources.
On Linux, `CONTAINER[=debian|fedora|alpine|<image>]` and `CONTAINER_ARCH=<arch>` run the
commands in a container. Each copy keeps its own build products for incremental builds and
restores executable permissions from the Git index.
Use `./build.ps1 -h WSL` or `./build.sh -h CONTAINER` for the paths inside that environment.
[Upstream build driver](https://github.com/yugeun-song/c-programming/blob/63f0e8090fef45a1bbdadf3f162fd87db0740b18/README.md#build-and-run).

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
a toolchain and runtime separately.

`CC=<compiler>` on the command line can also name the target directly. `TRIPLE=`
selects the Clang target. When a preset accompanies either override, the compiler
must still produce the target named by that preset.

## External runners

Host-to-target combinations depend on the SDK, runner and debugger available on the host.
`doctor <preset>` probes the toolchain and reports its runner and system emulator. Pass
`RUNNER=<command>` to integrate an external launcher with `run` and `check`. The launcher
receives the local executable path and its arguments and returns the program's exit status.
A guest launcher must transfer the file or make the path available inside the guest.

```sh
./build.sh run x86_64-windows-clang SYSROOT="$WINDOWS_SDK" RUNNER=wine \
  TARGET=x86_64/abi/standalone_main
```

See [QEMU user mode](../qemu/user-mode.md) and [full-system QEMU](../qemu/system-mode.md) for emulated runs.

## Verification

Standard local verification:

```bash
./build.sh check-column-limit check-asm check-agents unused format-check tidy clangd-check check audit
```

Multi-target verification scripts under `scripts/`:

- `./scripts/probe-targets.sh`: probes OS, architecture and ISA combinations with Clang.
- `./scripts/verify-targets.sh`: runs available Linux presets, the x86_64 and common examples under Wine UCRT, and BSD assembly object checks.
- `./scripts/verify-bsd-kvm.sh`: links against FreeBSD/NetBSD/OpenBSD libc and runs on FreeBSD under QEMU/KVM.
