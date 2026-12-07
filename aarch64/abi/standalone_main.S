#include "common/linkage.h"

    .text
    .globl main
    .type main, %function
    .p2align 2
/*
 * Standalone AArch64 assembly program linked with the C runtime (main entry):
 * Calls printf("%s: %ld + %ld = %ld\n", "aarch64 standalone .S", 120, 30, 150)
 * using AAPCS64 (x0, x1, x2, x3, x4) and returns 0.
 */
main:
    SYM_LANDING_PAD
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    adrp x0, .Lfmt
    add x0, x0, :lo12:.Lfmt
    adrp x1, .Larch
    add x1, x1, :lo12:.Larch
    mov x2, #120
    mov x3, #30
    add x4, x2, x3
    bl printf
    mov w0, #0
    ldp x29, x30, [sp], #16
    ret
    .size main, . - main

    .section .rodata
.Larch:
    .asciz "aarch64 standalone .S"
.Lfmt:
    .asciz "%s: %ld + %ld = %ld\n"

SYM_GNU_NOTES
