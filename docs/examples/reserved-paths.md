# Reserved example paths

Create a reserved directory when adding its first example.

| Directory | Reserved file names |
|---|---|
| `{x86_64,aarch64,riscv/rv64}/abi/` | `weighted_sum_call.c`, `weighted_sum_callee.S`, `weighted_sum_callee.h` |
| `{x86_64,aarch64,riscv}/alu/` | `add_carry.c`, `scaled_index.c` |
| `x86_64/simd/`, `aarch64/neon/` | `vector_add.c` |
| `{x86_64,aarch64,riscv/rv32,riscv/rv64}/system/` | `raw_syscall_exit.S` |
| `riscv/bitmanip/` | `zbb_clz_cpop.c` |
| `riscv/rv32/alu/` | `pair_add64.S` |
| `riscv/rv64/alu/` | `word_ops.S`, `word_sign_extend.c` |
| `riscv/rv64/system/` | `sv39_pte_decode.c` |

The topic names `atomic/`, `bitmanip/`, `control/` and `memory/` are also reserved under all three architecture roots. The RISC-V root additionally reserves shared `abi/`, `compressed/`, `simd/` and `system/` topics.
