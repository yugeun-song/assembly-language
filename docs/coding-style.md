# Coding Style

C sources follow the shared `c-programming` conventions.
[Upstream C coding style](https://github.com/yugeun-song/c-programming/blob/c1a566eaa7d5882cc43061cde78094b818058e67/docs/coding-style.en.md).

## Design Philosophy & Borrowed Conventions

When the upstream coding style in [`c-programming`](https://github.com/yugeun-song/c-programming) evolves, rebuild or synchronize this repository against the following mapping:

| section in `c-programming/docs/coding-style.en.md` | rule adopted in `assembly-language` |
|---|---|
| **1.1 Applicability** | Cross-platform C and assembly rules; AI agent generation and static review rules |
| **2.1 Simple, intuitive, conventional code** | Stack simple lines that map 1:1 to machine instructions; no nested ternary or comma-operator puzzles; no assignments inside control conditions |
| **2.2 Avoiding name collisions** | Avoid identifiers reserved by C11/C23 or POSIX (`bool`, `true`, `false`, `nullptr`, `typeof`, `strlcpy`) |
| **3.1 Language standard** | Explicit **`-std=gnu11`** (`CMAKE_C_STANDARD 11`, `CMAKE_C_EXTENSIONS ON`), matching the Linux kernel baseline |
| **3.2 Platform APIs** | Direct platform and compiler primitives (`__asm__ volatile`, `__attribute__((aligned(...)))`, `__builtin_*`, `__atomic_*`, `<immintrin.h>`, `<arm_neon.h>`, `<riscv_vector.h>`) without extra wrapper layers |
| **3.3 Marking extensions** | Extension keywords use double underscores (`__asm__`, `__typeof__`, `__attribute__`) so they compile cleanly under `-pedantic` without suppressing `-Wlanguage-extension-token` |
| **4.1–4.9 Files & headers** | `snake_case` file names, UTF-8 without BOM, LF, 4-space indentation across `.c`, `.h`, and `.S`, final newline, feature-test macros on line 1, uppercase path-based include guards with trailing `#endif /* ... */` comment |
| **5.1–5.19 Formatting** | 100-column hard limit (`check-column-limit`), opening function brace on a new line (`AfterFunction: true`), mandatory control-flow braces (`InsertBraces: true`), pointer `*` attached to variable name, no vertical alignment of declarations/comments, multi-line macro `\` aligned on the right, preprocessor `#` pinned to column 1 with 1-space-per-depth indentation after `#` |
| **5.3 Breaking long expressions** | End lines with the conditional operators `?` and `:`. Align both result operands with the condition. Break a long assignment inside the expression on its right-hand side. |
| **5.11 Brace initialization** | Indent the members of a nested initializer by four spaces. |
| **5.20 GCC/Clang inline assembly** | One instruction per string literal; every string except the final one ends with `\n\t`; enforced automatically by `python3 scripts/tools.py check-asm` |
| **6.1–6.10 Naming** | `snake_case` functions/variables/tags/labels, `UPPER_SNAKE_CASE` macros/enums, verb-first function names, `is_`/`has_`/`can_`/`should_` boolean names, `g_`/`gs_`/`s_` static storage prefixes, explicit `struct`/`enum` tags without `typedef` |
| **7.1–7.11 Declarations & types** | Exact-width types from `<stdint.h>` (`uint64_t`, `uint32_t`, `int32_t`, `uintptr_t`) and `size_t` to eliminate LP64 vs LLP64 data-model drift across Unix and Windows |
| **10.3 Pointer parameters** | Unmodified pointers default to `const T *`; parameters whose target is mutated carry the `mut_` prefix; function parameters themselves are never modified in place (`./build.sh params`, MISRA C:2012 Rule 17.8) |
| **14.1–14.4 Tooling** | `.clang-format`, `.editorconfig`, `.gitattributes`, `clang-tidy`, `clangd`, `cppcheck`, and compiler flag probing under `-Werror` |

### Assembly-Specific Style Extensions (`.S` and Inline Asm)

Put GAS examples in the architecture and topic directory for the instructions they teach. Use the same name for examples that cover the same topic across architectures. Document shared GAS directives here and keep any macros that several architectures use in `common/`.

`common/linkage.h` wraps its `__ASSEMBLER__` GAS macro block in `/* clang-format off */` so `clang-format` leaves assembler directives intact.

1. **Standalone Assembly Executables vs C-Linked `.S` Modules**:
   - **Pure Freestanding Assembly (Default)**: By default, `add_program(...)` builds without the C runtime or `libc` (`-ffreestanding -nostdlib -static`, `_start` entry point). Plain study files (`.S` or `.s`) do not need `common/linkage.h`, `SYM_LANDING_PAD`, or `SYM_GNU_NOTES`.
   - **Hosted (`STDLIB`) `.S` Executables and C-Linked `.S` Modules**: Targets that genuinely require `glibc`/`stdlib` (such as C ABI interop or `printf` examples) opt in per target with `STDLIB` in `CMakeLists.txt`. Files that include `common/linkage.h` use `SYM_LANDING_PAD` (or `SYM_FUNC_START` / `SYM_FUNC_END`) and `SYM_GNU_NOTES` so Release keeps IBT/SHSTK or BTI markings and ELF/Mach-O/PE symbol rules stay consistent. Since RV32 and RV64 already live in separate `riscv/rv32/` and `riscv/rv64/` directories, RV32 sources write `lw`/`sw` directly and RV64 sources write `ld`/`sd` directly without indirection macros.
2. **4-Space Indentation in Assembly Files**: Both GAS and LLVM MC treat spaces and tabs identically as horizontal token delimiters. To keep `.c`, `.h`, `.S`, and `.s` uniform and avoid mixed tab/space diffs, standalone assembly files use 4-space indentation (`check-asm` rejects literal `\t` characters). Labels sit at column 1; instructions and directives sit at column 5 (4 spaces). Inside C inline assembly strings, keep `\n\t` per Section 5.20 so compiler-generated `.s` listings indent instructions cleanly.
3. **Assembly Extensions (`.S` and `.s`)**: Use `.S` when C preprocessing (`#include`, `#define`) is needed and `.s` for raw GAS input without preprocessing. Both are assembled through the configured compiler driver (`gcc` or `clang`).
4. **AT&T Syntax Default on `x86_64`**: Keep GAS default AT&T syntax (`op src, dst`, `%reg`, `$imm`) so GCC and Clang integrated assemblers behave identically without `.intel_syntax noprefix` symbol-lookup ambiguities.
5. **Freestanding by Default vs `STDLIB` Opt-In**:
   - **Policy**: Do not link `glibc`, `libc`, or C runtime startup objects unless a target genuinely cannot function without them (for example, C calling-convention / ABI interop, `printf`-based formatting demos, or C runtime integration).
   - Every `add_program(...)` target builds freestanding (`-ffreestanding -nostdlib -static`, `_start` entry point, zero `crt1.o` or `libc` code) by default.
   - Pass `STDLIB` to `add_program(...)` only on the specific targets that require the platform C runtime and standard library.
6. **Intrinsic Origin Comments**:
   - Every `#include` of an intrinsic or builtin header carries a trailing comment naming its [origin category](#intrinsic-origin-categories): `ISO C<ver> standard`, `arch vendor spec: <spec> (<compilers>)`, `compiler extension: <toolchain>`, or `third-party: <project>`.
   - Files that use headerless compiler builtins (`__builtin_*`, `__atomic_*`) place a single-line comment after the `#include` block naming the toolchain (for example, `/* compiler extension: GCC/Clang __builtin_* (no header, not MSVC) */`).

## Intrinsic origin categories

Compiler intrinsics and builtins come from compiler resource headers rather than `libc`. Every source using them labels their origin with one of four comments:

| Category | Examples | Comment format |
|---|---|---|
| ISO C standard | `<stdatomic.h>`, `<stdbit.h>` | `/* ISO C11 standard */` |
| Arch vendor spec | `<emmintrin.h>`, `<immintrin.h>`, `<arm_neon.h>`, `<riscv_vector.h>` | `/* arch vendor spec: Intel SSE2 (GCC, Clang, MSVC) */` |
| Compiler extension | `__builtin_*`, `__atomic_*`, `<cpuid.h>`, `<x86intrin.h>` | `/* compiler extension: GCC/Clang */` |
| Third-party | SIMDe (avoided by default) | `/* third-party: <project> */` |
