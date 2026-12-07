#include "common/linkage.h"

    .text
    .globl main
    .type main, %function
    .p2align 2
/*
 * Standalone RISC-V (RV64) assembly program linked with the C runtime (main entry):
 * Calls printf("%s: %ld + %ld = %ld\n", "riscv64 standalone .S", 120, 30, 150)
 * using the RISC-V psABI (a0, a1, a2, a3, a4) and returns 0.
 */
main:
    SYM_LANDING_PAD
    addi sp, sp, -16
    sd ra, 8(sp)
    sd s0, 0(sp)
    addi s0, sp, 16

    lla a0, .Lfmt
    lla a1, .Larch
    li a2, 120
    li a3, 30
    add a4, a2, a3
    call printf

    li a0, 0
    ld s0, 0(sp)
    ld ra, 8(sp)
    addi sp, sp, 16
    ret
    .size main, . - main

    .section .rodata
.Larch:
    .asciz "riscv64 standalone .S"
.Lfmt:
    .asciz "%s: %ld + %ld = %ld\n"

SYM_GNU_NOTES
