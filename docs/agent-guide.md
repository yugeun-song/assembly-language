# assembly-language

These rules bind every AI coding agent that works in this repository.

## Read first

- `README.md`: layout, build types, presets, and commands.
- `docs/coding-style.md`: the C conventions taken from `c-programming` and
  the rules for `.S` files and inline assembly.
- `docs/targets.md` and `docs/riscv-naming.md` when a change touches a
  preset, an OS, or a RISC-V extension.

## Verification

Every change must pass this pipeline before you report it as done:

```bash
./build.sh check x86_64-linux-gcc
python3 scripts/run.py --test x86_64-linux-gcc
for check in check-column-limit check-asm check-agents unused format-check tidy clangd-check; do
    python3 scripts/tools.py "$check" || exit
done
```

Run the build and runtime commands with every preset the host can build and
execute. Choose `--preset` for source analysis when several compile databases
exist. Report skipped builds or tests with the reason.

## Platform and target scope

- **Bare-metal must stay host-OS-independent**: Keep `bare-build`,
  `common/bare-metal/`, and `scripts/run.py --bare` free of Linux-host-only
  assumptions so they work on Linux, BSD, macOS, and Windows wherever an ELF
  cross toolchain and `qemu-system-<arch>` are installed.
- **User-mode assumes Linux**: Both default freestanding (`-nostdlib -static`)
  and `STDLIB`/`glibc` user-mode programs target Linux ELF. Do not add fragile
  workarounds to emulate static `-nostdlib` user binaries or `qemu-user` on
  macOS or Windows; rely on `CONTAINER=`, `WSL`, or `--system` there.
- **Never drop multi-architecture, cross-build, or QEMU emulation**: Preserve
  `x86_64`, `aarch64`, `riscv32`, and `riscv64` targets, cross-build presets,
  and QEMU user/system execution in every change.
- **Track upstream QEMU board memory maps in `common/bare-metal/boards.json`**:
  QEMU hardcodes `q35` and `virt` physical memory maps in its upstream C
  sources rather than an external config file. Keep `boards.json`,
  `common/bare-metal/layout.ld`, startup page tables, and docs aligned with
  the latest upstream QEMU by measuring `info mtree -f` whenever QEMU updates or changes board layouts (add version-aware handling if an
  upstream layout change breaks older QEMU). Always account for how `-m`
  DRAM sizing affects the layout (such as the `x86_64` `q35` 2 GiB PCI MMIO
  hole at `[0x80000000, 0xffffffff]`, high PCIe MMIO boundaries on `aarch64`
  and `riscv`, and the startup initial identity-map span).

## Sources

- Register every program explicitly in `CMakeLists.txt` with
  `add_program`. Nothing is globbed.
- Put a source under `<arch>/<topic>/`. Put RISC-V sources that need one
  XLEN under `riscv/rv32/<topic>/` or `riscv/rv64/<topic>/`, and sources
  that build for both under `riscv/<topic>/`.
- A program that shows the same concept on several architectures uses the
  same topic directory and the same file name on each of them. The one
  exception is SIMD: `aarch64/neon/` holds what `x86_64/simd/` and
  `riscv/simd/` hold.
- Keep compiler and linker flags in `cmake/flags.cmake`. Keep them in line
  with `c-programming` unless assembly sources need a difference, and
  document every difference in `README.md`.
- Annotate every intrinsic header `#include` with its origin category
  (`ISO C<ver> standard`, `arch vendor spec: <spec> (<compilers>)`,
  `compiler extension: <toolchain>`, or `third-party: <project>`), and
  annotate files using headerless compiler builtins (`__builtin_*`,
  `__atomic_*`) right after their `#include` block.

## Assembly

- Inline assembly: put one instruction in each string literal, and end
  every string except the last with `\n\t`.
- Never write to an input-only operand. Use `"+r"` for an operand that is
  read and written, and `"=&r"` (earlyclobber) when an output is written
  before every input is consumed.
- Declare `"cc"` when the asm changes condition flags, and `"memory"` when
  it reads or writes memory outside its explicit operands.
- `.S` and `.s` files: 4-space indentation and no tab characters, labels at
  column 1, `#` at column 1 (in `.S`), AT&T syntax on `x86_64`.
- Programs in `CMakeLists.txt` build freestanding (`-ffreestanding -nostdlib
  -static`) by default. Pass `STDLIB` only on targets that genuinely require
  `glibc`/`libc` or the C runtime.
- Use `SYM_LANDING_PAD` (`SYM_FUNC_START` adds it) and `SYM_GNU_NOTES` from
  `common/linkage.h` only in files that include `common/linkage.h` (such as
  `STDLIB`, C-linked, or bare-metal startup files); plain freestanding assembly
  files do not need that boilerplate.
- Preserve callee-saved registers: `rbx, rbp, r12–r15` on System V
  `x86_64`; `rbx, rbp, rdi, rsi, r12–r15, xmm6–xmm15` on Microsoft x64;
  `x19–x28, x29, x30` on `aarch64`; `s0–s11, ra` on `riscv`.
- Keep the stack 16-byte aligned at every call boundary.

## Commits

- Commits assisted by Antigravity use the `Assisted-by: Antigravity`
  trailer.
