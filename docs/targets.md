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
