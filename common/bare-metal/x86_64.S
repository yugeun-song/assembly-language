#include "common/linkage.h"

.equ XEN_ELFNOTE_PHYS32_ENTRY, 18
.equ EFER_MSR, 0xc0000080
.equ EFER_LME, 1 << 8
.equ CR4_PAE, 1 << 5
.equ CR0_PG, 1 << 31
.equ PAGE_TABLE_FLAGS, 0x03
.equ LARGE_PAGE_FLAGS, 0x83
.equ LARGE_PAGE_SIZE, 1 << 21
.equ PAGE_ENTRIES, 512
.equ CODE_SELECTOR, 8
.equ DATA_SELECTOR, 16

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
    movl %eax, %cr4
    movl $pml4, %eax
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
    call BARE_ENTRY
1:
    hlt
    jmp 1b
SYM_FUNC_END(long_mode_entry)

.section .rodata
.balign 8
gdt:
.quad 0
.quad 0x00af9a000000ffff
.quad 0x00cf92000000ffff
gdt_end:
gdt_pointer:
.word gdt_end - gdt - 1
.long gdt

.section .data.boot, "aw", @progbits
.balign 4096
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

SYM_GNU_NOTES
