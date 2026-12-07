#include "common/linkage.h"

    .text
    .globl main
    .type main, %function
    .p2align 2
main:
    SYM_LANDING_PAD
    addi sp, sp, -16
    sw ra, 12(sp)
    sw s0, 8(sp)
    addi s0, sp, 16

    lla a0, .Lfmt
    lla a1, .Larch
    li a2, 120
    li a3, 30
    add a4, a2, a3
    call printf

    li a0, 0
    lw s0, 8(sp)
    lw ra, 12(sp)
    addi sp, sp, 16
    ret
    .size main, . - main

    .section .rodata
.Larch:
    .asciz "riscv32 standalone .S"
.Lfmt:
    .asciz "%s: %ld + %ld = %ld\n"

SYM_GNU_NOTES
