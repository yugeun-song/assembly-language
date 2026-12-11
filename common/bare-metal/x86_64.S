#include "common/bare-metal/note.h"
#include "common/linkage.h"

.equ XEN_ELFNOTE_PHYS32_ENTRY, 18
.equ EFER_MSR, 0xc0000080
.equ EFER_LME, 1 << 8
.equ CR4_PAE, 1 << 5
.equ CR4_OSFXSR, 1 << 9
.equ CR4_OSXMMEXCPT, 1 << 10
.equ CR4_LA57, 1 << 12
.equ CR4_OSXSAVE, 1 << 18
.equ CR0_MP, 1 << 1
.equ CR0_EM, 1 << 2
.equ CR0_TS, 1 << 3
.equ CR0_PG, 1 << 31
#if defined(BARE_MODE_ID) && (BARE_MODE_ID == BARE_MODE_USER)
.equ PAGE_TABLE_FLAGS, 0x07
.equ LARGE_PAGE_FLAGS, 0x87
#else
.equ PAGE_TABLE_FLAGS, 0x03
.equ LARGE_PAGE_FLAGS, 0x83
#endif
.equ LARGE_PAGE_SIZE, 1 << 21
.equ PAGE_ENTRIES, 512
.equ CODE_SELECTOR, 8
.equ DATA_SELECTOR, 16
.equ USER_CODE_SELECTOR, 24 | 3
.equ USER_DATA_SELECTOR, 32 | 3

/* QEMU uses the PVH note to enter bare_start in 32-bit protected mode with paging off. */
.section .note.pvh, "a", @note
.balign 4
.long 4, 4, XEN_ELFNOTE_PHYS32_ENTRY
.asciz "Xen"
.long bare_start

.section .text.boot, "ax", @progbits
.code32
SYM_FUNC_START(bare_start)
    cli
    lgdt gdt_pointer
    movl %cr4, %eax
    orl $CR4_PAE, %eax
#ifdef BARE_ADDR_MODE_5LEVEL
    orl $CR4_LA57, %eax
#endif
    movl %eax, %cr4
#ifdef BARE_ADDR_MODE_5LEVEL
    movl $pml5, %eax
#else
    movl $pml4, %eax
#endif
    movl %eax, %cr3
    movl $EFER_MSR, %ecx
    rdmsr
    orl $EFER_LME, %eax
    wrmsr
    movl %cr0, %eax
    orl $CR0_PG, %eax
    movl %eax, %cr0
    ljmpl $CODE_SELECTOR, $long_mode_entry
SYM_FUNC_END(bare_start)

.code64
SYM_FUNC_START(long_mode_entry)
    movw $DATA_SELECTOR, %ax
    movw %ax, %ds
    movw %ax, %es
    movw %ax, %ss
    leaq bare_stack_top(%rip), %rsp
    cld

    /* Enable x87 FPU and SSE/SSE2; enable XSAVE/AVX/AVX-512 when supported. */
    movq %cr0, %rax
    andq $~(CR0_EM | CR0_TS), %rax
    orq $CR0_MP, %rax
    movq %rax, %cr0
    movq %cr4, %rax
    orq $(CR4_OSFXSR | CR4_OSXMMEXCPT), %rax
    movq %rax, %cr4
    fninit
    movl $1, %eax
    cpuid
    testl $(1 << 26), %ecx
    jz 2f
    movq %cr4, %rax
    orq $CR4_OSXSAVE, %rax
    movq %rax, %cr4
    movl $0x0d, %eax
    xorl %ecx, %ecx
    cpuid
    andl $0xe7, %eax
    xorl %edx, %edx
    xorl %ecx, %ecx
    xsetbv
2:
#if defined(BARE_MODE_ID) && (BARE_MODE_ID == BARE_MODE_USER)
    /* Drop to 64-bit Ring 3 via iretq (SS, RSP, RFLAGS, CS, RIP). */
    pushq $USER_DATA_SELECTOR
    pushq %rsp
    addq $8, (%rsp)
    pushq $0x002
    pushq $USER_CODE_SELECTOR
    leaq BARE_ENTRY(%rip), %rax
    pushq %rax
    iretq
#else
    call BARE_ENTRY
1:
    hlt
    jmp 1b
#endif
SYM_FUNC_END(long_mode_entry)

.section .rodata
.balign 8
gdt:
.quad 0
.quad 0x00af9a000000ffff
.quad 0x00cf92000000ffff
.quad 0x00affa000000ffff
.quad 0x00cff2000000ffff
gdt_end:
gdt_pointer:
.word gdt_end - gdt - 1
.long gdt

.section .data.boot, "aw", @progbits
.balign 4096
#ifdef BARE_ADDR_MODE_5LEVEL
pml5:
.long pml4 + PAGE_TABLE_FLAGS, 0
.zero (PAGE_ENTRIES - 1) * 8
#endif
pml4:
.long pdpt + PAGE_TABLE_FLAGS, 0
.zero (PAGE_ENTRIES - 1) * 8
pdpt:
.long page_directory + PAGE_TABLE_FLAGS, 0
.zero (PAGE_ENTRIES - 1) * 8
page_directory:
/* The initial page directory identity-maps only the lowest 1 GiB. */
.set page, 0
.rept PAGE_ENTRIES
.quad (page * LARGE_PAGE_SIZE) | LARGE_PAGE_FLAGS
.set page, page + 1
.endr

BARE_METAL_NOTE
SYM_GNU_NOTES
