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
python3 scripts/runtime.py test x86_64-linux-gcc
for check in check-column-limit check-asm check-agents unused format-check tidy clangd-check; do
    python3 scripts/tools.py "$check" || exit
done
```

Run the build and runtime commands with every preset the host can build and
execute. Choose `--preset` for source analysis when several compile databases
exist. Report skipped builds or tests with the reason.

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
- `.S` files: 4-space indentation and no tab characters, labels at column 1,
  `#` at column 1, AT&T syntax on `x86_64`.
- Start every function in a `.S` file with `SYM_LANDING_PAD`
  (`SYM_FUNC_START` adds it) and end the file with `SYM_GNU_NOTES`, both from
  `common/linkage.h`. Release then keeps the IBT/SHSTK or BTI marking of the
  binary.
- Preserve callee-saved registers: `rbx, rbp, r12–r15` on System V
  `x86_64`; `rbx, rbp, rdi, rsi, r12–r15, xmm6–xmm15` on Microsoft x64;
  `x19–x28, x29, x30` on `aarch64`; `s0–s11, ra` on `riscv`.
- Keep the stack 16-byte aligned at every call boundary.

## Commits

- Commits assisted by Antigravity use the `Assisted-by: Antigravity`
  trailer.
