# Targets

A preset selects the executable's operating system, CPU architecture and compiler family.
A cross build needs a target compiler and SDK with headers, startup objects and libraries.
Execution also needs a runner for that guest ABI.

| Target OS or distribution | Architectures | Compilers | C runtime and format | Execution |
|---|---|---|---|---|
| Linux (including Arch, Debian, Fedora and Alpine) | x86_64, AArch64, RV64 | GCC, Clang | glibc or musl, ELF | Native, Linux QEMU user mode or a Linux guest |
| FreeBSD | x86_64, AArch64, RV64 | GCC, Clang | FreeBSD libc, ELF | Native or a FreeBSD guest |
| OpenBSD | x86_64, AArch64, RV64 | GCC, Clang | OpenBSD libc, ELF | Native or an OpenBSD guest |
| NetBSD | x86_64, AArch64, RV32, RV64 | GCC, Clang | NetBSD libc, ELF | Native or a NetBSD guest |
| Windows | x86_64 | GNU-driver Clang | UCRT, PE32+ | Native, Wine where available or a Windows guest |

RV32 Linux names select [bare-metal builds booted through OpenSBI](qemu/bare-metal.md).
Use NetBSD for the hosted RV32 example.

FreeBSD and OpenBSD publish RV64 ports. NetBSD also publishes RV32 kernels and sets.
[FreeBSD platforms](https://www.freebsd.org/platforms/),
[OpenBSD platforms](https://www.openbsd.org/plat.html),
[NetBSD RV32 release files](https://archive.netbsd.org/pub/NetBSD-archive/NetBSD-11.0/riscv-riscv32/).

On macOS, use a Linux, BSD or Windows preset with a cross toolchain and SDK, or build inside
the corresponding guest. The project produces ELF and PE executables. See the [macOS cross-build example](building/toolchains.md#cross-building-on-macos) and the [Apple Silicon HVF example](qemu/system-mode.md).

Run `./build.sh doctor <preset>` to check the compiler and SDK available on the host. See the [build command reference](building/commands.md#external-runners) for using Wine or another guest launcher.

## Assumptions and dependencies by case

Although this repository aims to stay as architecture- and OS-independent as possible, binary formats, calling conventions, syscalls, and hardware boards impose unavoidable boundaries. Dependencies and implicit baseline assumptions are isolated per case:

| Case | Entry / build | Unavoidable assumptions & dependencies | Implicit baseline assumptions (not written in payload source) | Where to change them |
|---|---|---|---|---|
| **Freestanding user-mode** (default `add_program(...)`) | `_start`, `-ffreestanding -nostdlib -static` | Linux ELF format; target Linux syscall ABI; Linux host kernel (`--native`) or `qemu-<arch>` (`--qemu-user`). No `crt1.o`, `libc`, dynamic linker, sysroot, `gprof`, sanitizers, or `common/linkage.h`. | Default linker script and virtual load address; kernel-initialized stack; `-fno-stack-protector -fno-pie -fno-sanitize=all -Wl,-z,noexecstack`; LTO off. | [CMakeLists.txt](../CMakeLists.txt) (`add_program`), [cmake/flags.cmake](../cmake/flags.cmake) (`gnu_nostdlib_*`), [scripts/run.py](../scripts/run.py) (`run_user`) |
| **Hosted user-mode** (`add_program(... STDLIB)`, opt-in only) | `main`, platform C runtime | Platform OS ABI and calling convention (SysV AMD64, Microsoft x64, AAPCS64, RISC-V psABI); `libc` (`glibc`/`musl`/UCRT); dynamic linker and cross sysroot (`-L`); `common/linkage.h`. | Debug/Sanitize: `-O0 -no-pie` + GCC `-pg` (`gprof`); Release: `-O2 -fPIE -pie`, hardening (`-fstack-protector-strong`, CET/BTI, `_FORTIFY_SOURCE=3`, RELRO/NOW), LTO; `/usr/<arch>-linux-gnu` sysroot lookup. | [CMakeLists.txt](../CMakeLists.txt) (`STDLIB`, `NO_GPROF`, `OPTIMIZED`), [cmake/flags.cmake](../cmake/flags.cmake), [common/linkage.h](../common/linkage.h) |
| **Bare-metal** (`build.sh bare-build` + `scripts/run.py --bare`) | `bare_start` → `bare_main`, ELF + `PT_NOTE` (`BARE`) | Linux ELF toolchain; [layout.ld](../common/bare-metal/layout.ld); [boards.json](../common/bare-metal/boards.json) QEMU board map/MMIO; ELF calling convention when mixing with C. No guest OS, syscalls, `libc`, or sysroot. | Single-core boot with interrupts masked; 256 KiB stack (`bare_stack_top`, 16B aligned); identity map (`x86_64` low 1 GiB, `aarch64` `[0x00000000, 0x3fffffff]` Device + `[0x40000000, 0x7fffffff]` Normal, RISC-V `[0x00000000, 0xffffffff]`); FP/SIMD/vector enabled (`x87`/SSE/AVX `XCR0`, NEON/SVE, `sstatus.FS`/`VS`); `medany`/`-mno-relax`/`lp64d`/`ilp32d` (RISC-V); `-fno-pie -fno-stack-protector -fno-unwind-tables`; QEMU `-cpu max -m 1G`. | [common/bare-metal/boards.json](../common/bare-metal/boards.json), [cmake/bare-metal.cmake](../cmake/bare-metal.cmake), [build.cmake](../build.cmake), [common/bare-metal/layout.ld](../common/bare-metal/layout.ld), `common/bare-metal/*.S` & `note.h`, [scripts/run.py](../scripts/run.py) |
| **Full-system QEMU** (`scripts/run.py --system`) | External kernel / disk / firmware | Guest kernel, rootfs, or firmware image and `qemu-system-<arch>`. | Default machine (`q35` / `virt`), `-cpu max`, `-m 512M`, `-accel tcg`, `-nographic`, `-snapshot` disk, RISC-V `-bios default`. | [scripts/run.py](../scripts/run.py) CLI flags or `build_system_command` |

### Common baselines and OS-specific boundaries

- **Common baselines**: Little-endian targets, GAS syntax (AT&T on `x86_64`), assembly invoked through the compiler driver (not raw `as`/`ld`), ELF DWARF with local symbols preserved in Debug and bare-metal builds (`-ggdb3`, `-Wa,-L`, `-Wl,--discard-none`), and ELF header/`PT_INTERP`/`PT_NOTE` validation in [scripts/run.py](../scripts/run.py).
- **Global CLI overrides**: Pass `CC=`, `LD=`, `CFLAGS=`, `ASMFLAGS=`, `LDFLAGS=`, `MARCH=`, or `SYSROOT=` to `./build.sh`, or edit [CMakePresets.json](../CMakePresets.json) and [cmake/flags.cmake](../cmake/flags.cmake).
- **Scope policy**: Bare-metal targets stay host-OS-independent (Linux, BSD, macOS, and Windows with an ELF cross toolchain and `qemu-system-<arch>`). User-mode targets assume Linux ELF. Multi-architecture (`x86_64`, `aarch64`, `riscv32`, `riscv64`), cross-builds, and QEMU user/system emulation are always preserved.
- **Why user-mode assumes Linux while bare-metal is host-OS-independent**:
  - **Bare-metal** depends only on an ELF cross toolchain and `qemu-system-<arch>`, so it works identically on Linux, BSD, macOS, and Windows.
  - **macOS** forbids static (`-static`) user-mode binaries and does not expose a stable syscall ABI (`libSystem` is required).
  - **Windows** does not expose stable raw syscall numbers (even `-nostdlib` PE32+ programs need `kernel32.dll` imports and `lld-link` flags).
  - **QEMU user mode (`qemu-<arch>`)** exists on Linux hosts only; non-Linux hosts should use `CONTAINER=`, `WSL`, or `scripts/run.py --system` for cross-architecture user-mode runs.
