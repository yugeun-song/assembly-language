#include "common/linkage.h"

    .text
#if defined(_WIN32)
/*
 * Standalone x86_64 Windows assembly program linked with UCRT (main entry):
 * Prints "%s: %ld + %ld = %ld\n" ("x86_64 standalone .S", 120, 30, 150) and returns 0.
 *
 * Microsoft x64 ABI:
 * - Arguments: the first four integer/pointer arguments go in rcx, rdx, r8, r9; the fifth
 *   and later arguments are placed on the stack above the 32-byte shadow space (32(%rsp),
 *   40(%rsp), ...), with 16-byte stack alignment before call.
 * - Callee-saved: rbx, rbp, rdi, rsi, r12~r15, xmm6~xmm15; SEH directives describe unwind info.
 * - Syscalls: Windows has no stable raw syscall ABI; call Win32 APIs or UCRT functions instead.
 *   MSVC UCRT inlines printf, so this calls __acrt_iob_func(1) and __stdio_common_vfprintf.
 */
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
 * Standalone x86_64 ELF assembly program linked with the C runtime (main entry):
 * Calls printf("%s: %ld + %ld = %ld\n", "x86_64 standalone .S", 120, 30, 150) and returns 0.
 *
 * System V AMD64 ABI (Linux / BSD):
 * - Arguments: the first six integer/pointer arguments go in rdi, rsi, rdx, rcx, r8, r9;
 *   the seventh and later arguments are placed on the stack (0(%rsp), 8(%rsp), ...).
 *   For variadic calls, al holds the number of vector arguments in XMM registers (0 here),
 *   and the stack must be 16-byte aligned before call.
 * - Callee-saved: rbx, rbp, r12~r15.
 * - Linux syscalls: syscall instruction with the number in rax and arguments in rdi, rsi, rdx,
 *   r10, r8, r9 (clobbers rcx, r11); return value is in rax. This STDLIB example calls printf.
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
