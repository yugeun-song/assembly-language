# Selecting the toolchain

| Option | Selection |
|---|---|
| `CC`, `TRIPLE`, `SYSROOT` | Compiler executable, Clang target triple and target SDK. GCC uses the ABI of the selected cross compiler. |
| `LIBC=glibc` or `LIBC=musl` | Linux libc. The build checks the interpreter of each linked ELF executable with `llvm-readelf` or `readelf`. Clang selects a musl triple for `LIBC=musl`. GCC needs a compiler configured for the selected libc. |
| `CRT=dynamic` or `CRT=static` | Windows CRT linkage. BSD presets use the target SDK's libc. |
| `AS=integrated` or `AS=external` | LLVM's integrated assembler or an external assembler. GCC uses an external assembler. |
| `BINUTILS=<dir>` | Driver search path for a target assembler named `as` and any linker variants in the same directory. |
| `LD=bfd`, `LD=lld`, `LD=gold` or `LD=mold` | Linker selected by the compiler driver. The linker must support the target format and ABI. Clang also accepts an absolute path. |
| `CFLAGS`, `ASMFLAGS`, `LDFLAGS` | Extra C, preprocessed assembly and linker arguments. |
| `QEMU_SYSROOT` | Root for QEMU user-mode's loader and libraries when it differs from the compiler sysroot. |

```sh
./build.sh run aarch64-linux-clang TARGET=aarch64/abi/standalone_main \
  LIBC=glibc AS=external BINUTILS="$AARCH64_BINUTILS" LD=lld
```

If Clang cannot locate the SDK's GCC startup objects and built-ins, pass the directory
containing `crtbegin.o` and `libgcc.a` through `CFLAGS=--gcc-install-dir=...` and
`ASMFLAGS=--gcc-install-dir=...`. The standalone assembly link uses the latter. The
Sanitize profile depends on sanitizer runtimes for the target.

Build `.S` through the GCC or Clang driver. Use `-x assembler-with-cpp` when another
suffix needs preprocessing. `gcc -S` and `clang -S` generate assembly from C. Use `-v`
or `-###` to inspect which programs the driver selects. For x86, source files use AT&T
syntax. An isolated GNU-style Intel syntax example can specify `.intel_syntax noprefix`,
then switch back with `.att_syntax prefix`. Inline assembly follows the compiler's
operand constraints and clobber rules.
[Clang toolchain](https://clang.llvm.org/docs/Toolchain.html),
[GCC tool search options](https://gcc.gnu.org/onlinedocs/gcc/Directory-Options.html).

## Cross-building on macOS

For a Linux cross build on macOS, use a Clang driver with the Linux backend, `ld.lld` and
an AArch64 Linux sysroot.

```sh
./build.sh debug aarch64-linux-clang CC="$LLVM_CLANG" LD="$LLVM_LLD" SYSROOT="$LINUX_SYSROOT"
```
