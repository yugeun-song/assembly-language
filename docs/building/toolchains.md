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
| `--sysroot` | Root for QEMU user-mode's loader and libraries when it differs from the compiler sysroot. |


The build scripts, Visual Studio, and `cmake --preset` select the hosted
toolchain through the same configure logic. For a Linux Clang cross build,
CMake can derive the sysroot from the matching GCC toolchain. Pass
`-DPROJECT_CC=<compiler>` or `-DCMAKE_SYSROOT=<dir>` to override discovery
when running CMake directly. CMake uses the resolved C driver for assembly
unless you set `CMAKE_ASM_COMPILER` explicitly. On Windows, CMake can use the
Clang and Ninja installed by Visual Studio when they are absent from PATH.
`build.ps1` can also find the CMake bundled with Visual Studio.
```sh
./build.sh debug aarch64-linux-clang TARGET=aarch64/abi/standalone_main \
  LIBC=glibc AS=external BINUTILS="$AARCH64_BINUTILS" LD=lld
python3 scripts/runtime.py run bin/aarch64-linux-clang/debug/aarch64/abi/standalone_main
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

## Toolchain families

GCC presets use GNU BFD, GNU binary utilities, GDB and gprof.
Clang presets use LLD, LLVM binary utilities and LLDB. The Windows preset uses the
MSVC ABI and the LLVM tools for that format. Use `doctor` to inspect the
resolved tools. LLDB under QEMU user mode needs its qemu-user platform plugin.

GCC Debug and Sanitize enable gprof where the target runtime supports it.
For Clang timing traces, set `CFLAGS=-fxray-instrument` and
`LDFLAGS=-fxray-instrument` on an XRay-capable target. Run the binary with
`XRAY_OPTIONS="patch_premain=true xray_mode=xray-basic"` and analyze the trace
with `llvm-xray account --instr_map=<binary> <trace>`. To include functions
below the default compiler size threshold, add `-fxray-instruction-threshold=<count>`
to `CFLAGS`.

Explicit linker, assembler and debugger overrides select the requested tool.
A linker or assembler must compile and link the actual target. GDB and LLDB
must be able to load its symbols to start a debugging session. Object-format
compatibility does not imply support for every instruction, relocation, debug
format or LTO representation. Share ordinary ELF objects or archives between
families only when the target ABI and the options used by both drivers agree.
LTO requires a pipeline that understands the compiler’s intermediate format.
Clang can use BFD for ThinLTO when a compatible LLVMgold plugin is installed.
Use `LTO=off` for a mixed link that works only with ordinary objects.
An explicit `LTO=on` fails if CMake cannot link with LTO.

## Cross-building on macOS

For a Linux cross build on macOS, use a Clang driver with the Linux backend, `ld.lld` and
an AArch64 Linux sysroot.

```sh
./build.sh debug aarch64-linux-clang CC="$LLVM_CLANG" LD="$LLVM_LLD" SYSROOT="$LINUX_SYSROOT"
```
