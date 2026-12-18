# assembly-language

Multi-architecture assembly and compiler-intrinsic study sources for **x86_64**, **AArch64**, and **RISC-V** (`RV32` and `RV64`). Built on the same CMake + Ninja architecture and flag-probing discipline as [`c-programming`](https://github.com/yugeun-song/c-programming), extended for standalone GNU Assembler (`.S`) modules, ISA extension probing, and freestanding (`-nostdlib`) binaries.

## Quick start

Build the examples for your host preset on Linux, BSD, or Windows. On Windows, use
`.\build.ps1` in place of `./build.sh`. On macOS, choose a cross preset or build in a guest.

```sh
./build.sh -h
./build.sh check
python3 scripts/run.py --test x86_64-linux-gcc
```

Pass the target printed by the build to the test command.

With no preset, the driver identifies the host CPU and OS, then checks the
target of the host `cc` (or the configured `CC`). Windows uses GNU-driver Clang
by default. The build fails if the native combination has no preset or a required
tool is missing. Name an explicit preset to cross-build, including on macOS.

The Debug profile keeps symbols for stepping through assembly. Sanitize needs target
sanitizer runtimes. Release enables optimization and the hardening flags supported by the
toolchain. Programs build freestanding (`-ffreestanding -nostdlib -static`) by default; see
[Build types](docs/building/commands.md#build-types) for `.S`/`.s` flag filtering and
`STDLIB`, `OPTIMIZED`, and `NO_GPROF` options.

### Shell completion

Run `source scripts/shell-completion.sh` in Bash or Zsh from the repository, or
`. .\scripts\shell-completion.ps1` in PowerShell. Then use Tab after `build.sh`
or `build.ps1` for commands, presets, options and values such as `TARGET=` and
`PROFILE=`. Bash and Zsh also complete paths for source and SDK options.

With `argcomplete` installed, the same Bash or Zsh script enables Tab completion
for `./scripts/run.py` and `./scripts/tools.py` when run from the checkout.

## Layout

Sources are grouped by architecture (and bit-width on RISC-V), then by topic:

| Path | Contents |
|---|---|
| `common/` | `linkage.h` (opt-in `.S` symbol/note macros for `STDLIB` and startup files) |
| `common/bare-metal/` | shared CPU startup (`*.S`), ELF `PT_NOTE` (`note.h`), board map config (`boards.json`), and linker script (`layout.ld`) |
| `x86_64/`, `aarch64/`, `riscv/rv32/`, `riscv/rv64/` | `abi/standalone_main.S` for ELF targets and Windows x64 |
| `docs/` | Build, target, QEMU, and source references |
| `CMakeLists.txt`, `CMakePresets.json` | program registry and multi-OS/arch presets |
| `build.cmake`, `build.sh`, `build.ps1`, `cmake/`, `containers/` | shared CMake build driver, target probes, flag tables and build container images (shared with `c-programming`) |
| `scripts/` | `run.py` for execution and debugging, `tools.py` for inspection, and `audit-binaries.py`, `check-asm.py`, `check-column-limit.py`, `target-info.py`, `probe-targets.sh`, `verify-targets.sh`, `verify-bsd-kvm.sh` |

Built binaries land in `bin/<preset>/<mode>/<arch>/<topic>/` and intermediates in `build/<preset>/`.
The separate `bare-build` command puts the ELF in `bin/<preset>/bare-metal/`
and its intermediates in `build/<preset>/bare-metal/` by default.

[Reserved example paths](docs/examples/reserved-paths.md) lists topics and file names to use
when adding examples.

## Execution cases and OS scope

The repository supports four execution cases: freestanding user-mode (default `add_program(...)`),
hosted user-mode (`STDLIB`), host-OS-independent bare-metal (`build.sh bare-build` +
`scripts/run.py --bare`), and full-system QEMU (`scripts/run.py --system`).

See [Targets and assumptions](docs/targets.md#assumptions-and-dependencies-by-case) for the
canonical OS-scope policy, per-case assumptions, implicit build defaults, and override points.

## Documentation

| Topic | Reference |
|---|---|
| Presets, OS boundaries, implicit assumptions, and override points | [Targets](docs/targets.md) |
| Build profiles, commands, and verification | [Build and run](docs/building/commands.md) |
| Compilers, libc, sysroots, assemblers, and linkers | [Selecting the toolchain](docs/building/toolchains.md) |
| Cross-architecture runs and symbol debugging with GDB or LLDB | [QEMU user mode](docs/qemu/user-mode.md) |
| Guests, OpenSBI, and kernel debugging | [Full-system QEMU](docs/qemu/system-mode.md) |
| Build and boot C or assembly at kernel or hypervisor privilege | [Bare-metal QEMU](docs/qemu/bare-metal.md) |
| C and assembly style, including intrinsic annotations | [Coding style](docs/coding-style.md) |
| RISC-V ISA, ABI, virtual memory, and profiles | [RISC-V naming](docs/riscv-naming.md) |

## Adding a program

Register every program explicitly in `CMakeLists.txt` (nothing is globbed). Cross-architecture pairs share matching topic paths and filenames.

```cmake
add_program(x86_64/basics/exit.s)                 # freestanding by default (-nostdlib -static)
add_program(riscv/rv32/abi/standalone_main.S STDLIB)  # opt-in when libc / C runtime is required
```
