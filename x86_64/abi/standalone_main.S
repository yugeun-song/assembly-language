#include "common/linkage.h"

    .text
#if defined(_WIN32)
    .seh_proc main
    SYM_FUNC_START(main)
    subq $72, %rsp
    .seh_stackalloc 72
    .seh_endprologue
    movl $1, %ecx
    call __acrt_iob_func
    movq %rax, %rdx
    leaq .Larch(%rip), %rax
    movq %rax, 40(%rsp)
    movl $120, %r10d
    movl $30, %r11d
    leal (%r10,%r11), %eax
    movq %r10, 48(%rsp)
    movq %r11, 56(%rsp)
    movq %rax, 64(%rsp)
    leaq 40(%rsp), %rax
    movq %rax, 32(%rsp)
    leaq .Lfmt(%rip), %r8
    xorl %ecx, %ecx
    xorl %r9d, %r9d
    call __stdio_common_vfprintf
    xorl %eax, %eax
    addq $72, %rsp
    ret
    .seh_endproc

    .section .rdata,"dr"
#else
    .globl main
    .type main, %function
    .p2align 4
/*
 * Standalone x86_64 assembly program linked with the C runtime (main entry):
 * Calls printf("%s: %ld + %ld = %ld\n", "x86_64", 120, 30, 150)
 * using the System V AMD64 ABI (rdi, rsi, rdx, rcx, r8, al=0) and returns 0.
 */
main:
    SYM_LANDING_PAD
    pushq %rbp
    movq %rsp, %rbp
    leaq .Lfmt(%rip), %rdi
    leaq .Larch(%rip), %rsi
    movl $120, %edx
    movl $30, %ecx
    leaq (%rdx,%rcx), %r8
    xorl %eax, %eax
    call printf
    xorl %eax, %eax
    popq %rbp
    ret
    .size main, . - main

    .section .rodata
#endif
.Larch:
    .asciz "x86_64 standalone .S"
.Lfmt:
    .asciz "%s: %ld + %ld = %ld\n"

SYM_GNU_NOTES
