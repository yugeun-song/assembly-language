#include "common/bare-metal/note.h"
#include "common/linkage.h"

#if defined(BARE_ADDR_MODE_SV32) || defined(BARE_ADDR_MODE_SV39) || \
    defined(BARE_ADDR_MODE_SV48) || defined(BARE_ADDR_MODE_SV57)
#define BARE_RISCV_MMU 1
#endif

/* Leaf PTE flags: V(0) | R(1) | W(2) | X(3) | A(6) | D(7), plus U(4) for user mode. */
#if defined(BARE_MODE_ID) && (BARE_MODE_ID == BARE_MODE_USER)
#define BARE_PTE_LEAF 0xdf
#else
#define BARE_PTE_LEAF 0xcf
#endif
#define BARE_PTE_PTR 0x01

#if defined(BARE_ADDR_MODE_SV32)
#define BARE_PT_COUNT 1
#elif defined(BARE_ADDR_MODE_SV39)
#define BARE_PT_COUNT 1
#define BARE_SATP_MODE 8
#elif defined(BARE_ADDR_MODE_SV48)
#define BARE_PT_COUNT 2
#define BARE_SATP_MODE 9
#elif defined(BARE_ADDR_MODE_SV57)
#define BARE_PT_COUNT 3
#define BARE_SATP_MODE 10
#endif

.section .text.boot, "ax", %progbits
SYM_FUNC_START(bare_start)
#if defined(BARE_MODE_ID) && (BARE_MODE_ID == BARE_MODE_MACHINE)
    /* M-mode entry (-bios none, no OpenSBI). */
    csrci mstatus, 8
    csrw mie, zero
    li t0, (1 << 13) | (1 << 9)
    csrs mstatus, t0
    csrw fcsr, zero
    la sp, bare_stack_top
#else
    /* Preserve the hart ID and device tree pointer passed by OpenSBI in a0 and a1. */
    csrci sstatus, 2
    csrw sie, zero
    /* Enable floating-point (FS=Initial) and vector (VS=Initial, WARL if no V) units. */
    li t0, (1 << 13) | (1 << 9)
    csrs sstatus, t0
    csrw fcsr, zero
    la sp, bare_stack_top
#endif

#ifdef BARE_RISCV_MMU
    /* Zero all page tables in .bss.boot. */
    la t0, bare_pt_root
    li t1, 4096 * BARE_PT_COUNT
    add t1, t0, t1
1:
#if __riscv_xlen == 32
    sw zero, 0(t0)
    addi t0, t0, 4
#else
    sd zero, 0(t0)
    addi t0, t0, 8
#endif
    bltu t0, t1, 1b

#if defined(BARE_ADDR_MODE_SV32)
    /* Identity-map all 4 GiB with 1024 4 MiB megapage PTEs. */
    la t0, bare_pt_root
    li t1, 0
    li t2, 1024
2:
    slli t3, t1, 20
    ori t3, t3, BARE_PTE_LEAF
    sw t3, 0(t0)
    addi t0, t0, 4
    addi t1, t1, 1
    bltu t1, t2, 2b

    la t0, bare_pt_root
    srli t0, t0, 12
    li t1, 1
    slli t1, t1, 31
    or t0, t0, t1
    sfence.vma zero, zero
    csrw satp, t0
    sfence.vma zero, zero
#else
    /* Chain upper table levels down to L2, then identity-map 0..4 GiB with 1 GiB gigapages. */
    la t0, bare_pt_root
#if BARE_PT_COUNT >= 2
    li t1, 4096
    add t2, t0, t1
    srli t3, t2, 12
    slli t3, t3, 10
    ori t3, t3, BARE_PTE_PTR
    sd t3, 0(t0)
    mv t0, t2
#endif
#if BARE_PT_COUNT >= 3
    add t2, t0, t1
    srli t3, t2, 12
    slli t3, t3, 10
    ori t3, t3, BARE_PTE_PTR
    sd t3, 0(t0)
    mv t0, t2
#endif

    li t1, 0
    li t2, 4
2:
    slli t3, t1, 28
    ori t3, t3, BARE_PTE_LEAF
    sd t3, 0(t0)
    addi t0, t0, 8
    addi t1, t1, 1
    bltu t1, t2, 2b

    la t0, bare_pt_root
    srli t0, t0, 12
    li t1, BARE_SATP_MODE
    slli t1, t1, 60
    or t0, t0, t1
    sfence.vma zero, zero
    csrw satp, t0
    sfence.vma zero, zero
#endif
#endif /* BARE_RISCV_MMU */

#if defined(BARE_MODE_ID) && (BARE_MODE_ID == BARE_MODE_USER)
    /* Drop from S-mode to U-mode via sret (clear SPP bit 8). */
    li t0, 1 << 8
    csrc sstatus, t0
    la t0, BARE_ENTRY
    csrw sepc, t0
    sret
#else
    call BARE_ENTRY
3:
    wfi
    j 3b
#endif
SYM_FUNC_END(bare_start)

#ifdef BARE_RISCV_MMU
.section .bss.boot, "aw", %nobits
.balign 4096
bare_pt_root:
    .space 4096 * BARE_PT_COUNT
#endif

BARE_METAL_NOTE
SYM_GNU_NOTES
