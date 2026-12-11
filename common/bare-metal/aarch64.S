#include "common/bare-metal/note.h"
#include "common/linkage.h"

#if defined(BARE_ADDR_MODE_4K_39) || defined(BARE_ADDR_MODE_4K_48) || \
    defined(BARE_ADDR_MODE_4K_52) || defined(BARE_ADDR_MODE_16K_36) || \
    defined(BARE_ADDR_MODE_16K_47) || defined(BARE_ADDR_MODE_16K_48) || \
    defined(BARE_ADDR_MODE_16K_52) || defined(BARE_ADDR_MODE_64K_42) || \
    defined(BARE_ADDR_MODE_64K_48) || defined(BARE_ADDR_MODE_64K_52)
#define BARE_AARCH64_MMU 1
#endif

#ifdef BARE_AARCH64_MMU

/* Translation granule (TCR_ELx.TG0), VA size (T0SZ), and FEAT_LPA2 (DS). */
#if defined(BARE_ADDR_MODE_4K_39)
#define BARE_TG0 0
#define BARE_T0SZ 25
#define BARE_DS 0
#define BARE_PT_ALIGN 4096
#define BARE_PT_SIZE 4096
#define BARE_PT_COUNT 1
#define BARE_BLOCK_SHIFT 30
#define BARE_DEV_BLOCKS 1
#define BARE_RAM_BLOCKS 1
#elif defined(BARE_ADDR_MODE_4K_48)
#define BARE_TG0 0
#define BARE_T0SZ 16
#define BARE_DS 0
#define BARE_PT_ALIGN 4096
#define BARE_PT_SIZE 4096
#define BARE_PT_COUNT 2
#define BARE_BLOCK_SHIFT 30
#define BARE_DEV_BLOCKS 1
#define BARE_RAM_BLOCKS 1
#elif defined(BARE_ADDR_MODE_4K_52)
#define BARE_TG0 0
#define BARE_T0SZ 12
#define BARE_DS 1
#define BARE_PT_ALIGN 4096
#define BARE_PT_SIZE 4096
#define BARE_PT_COUNT 3
#define BARE_BLOCK_SHIFT 30
#define BARE_DEV_BLOCKS 1
#define BARE_RAM_BLOCKS 1
#elif defined(BARE_ADDR_MODE_16K_36)
#define BARE_TG0 2
#define BARE_T0SZ 28
#define BARE_DS 0
#define BARE_PT_ALIGN 16384
#define BARE_PT_SIZE 16384
#define BARE_PT_COUNT 1
#define BARE_BLOCK_SHIFT 25
#define BARE_DEV_BLOCKS 32
#define BARE_RAM_BLOCKS 32
#elif defined(BARE_ADDR_MODE_16K_47)
#define BARE_TG0 2
#define BARE_T0SZ 17
#define BARE_DS 0
#define BARE_PT_ALIGN 16384
#define BARE_PT_SIZE 16384
#define BARE_PT_COUNT 2
#define BARE_BLOCK_SHIFT 25
#define BARE_DEV_BLOCKS 32
#define BARE_RAM_BLOCKS 32
#elif defined(BARE_ADDR_MODE_16K_48)
#define BARE_TG0 2
#define BARE_T0SZ 16
#define BARE_DS 0
#define BARE_PT_ALIGN 16384
#define BARE_PT_SIZE 16384
#define BARE_PT_COUNT 3
#define BARE_BLOCK_SHIFT 25
#define BARE_DEV_BLOCKS 32
#define BARE_RAM_BLOCKS 32
#elif defined(BARE_ADDR_MODE_16K_52)
#define BARE_TG0 2
#define BARE_T0SZ 12
#define BARE_DS 1
#define BARE_PT_ALIGN 16384
#define BARE_PT_SIZE 16384
#define BARE_PT_COUNT 3
#define BARE_BLOCK_SHIFT 25
#define BARE_DEV_BLOCKS 32
#define BARE_RAM_BLOCKS 32
#elif defined(BARE_ADDR_MODE_64K_42)
#define BARE_TG0 1
#define BARE_T0SZ 22
#define BARE_DS 0
#define BARE_PT_ALIGN 65536
#define BARE_PT_SIZE 65536
#define BARE_PT_COUNT 1
#define BARE_BLOCK_SHIFT 29
#define BARE_DEV_BLOCKS 2
#define BARE_RAM_BLOCKS 2
#elif defined(BARE_ADDR_MODE_64K_48)
#define BARE_TG0 1
#define BARE_T0SZ 16
#define BARE_DS 0
#define BARE_PT_ALIGN 65536
#define BARE_PT_SIZE 65536
#define BARE_PT_COUNT 2
#define BARE_BLOCK_SHIFT 29
#define BARE_DEV_BLOCKS 2
#define BARE_RAM_BLOCKS 2
#elif defined(BARE_ADDR_MODE_64K_52)
#define BARE_TG0 1
#define BARE_T0SZ 12
#define BARE_DS 0
#define BARE_PT_ALIGN 65536
#define BARE_PT_SIZE 65536
#define BARE_PT_COUNT 2
#define BARE_BLOCK_SHIFT 29
#define BARE_DEV_BLOCKS 2
#define BARE_RAM_BLOCKS 2
#endif

/* AttrIdx0 = Device-nGnRnE (0x00), AttrIdx1 = Normal WB-RA-WA (0xFF). */
#define BARE_MAIR_VALUE 0x000000000000ff00
#define BARE_DESC_TABLE 0x3
#if defined(BARE_MODE_ID) && (BARE_MODE_ID == BARE_MODE_USER)
/* Set AP[1] (bit 6, 0x40) so EL0 can read/write/execute mapped memory. */
#define BARE_DESC_AP_USER 0x40
#else
#define BARE_DESC_AP_USER 0x0
#endif
#define BARE_DESC_DEV_BLOCK (0x401 | BARE_DESC_AP_USER)
#if BARE_DS
/* Under FEAT_LPA2 (DS=1), bits [9:8] hold OA[51:50] instead of SH[1:0]. */
#define BARE_DESC_RAM_BLOCK (0x405 | BARE_DESC_AP_USER)
#else
#define BARE_DESC_RAM_BLOCK (0x705 | BARE_DESC_AP_USER)
#endif

/* IRGN0=0b01 (WB-RA-WA), ORGN0=0b01 (WB-RA-WA), SH0=0b11 (Inner Shareable). */
#define BARE_TCR_COMMON ((BARE_T0SZ) | (1 << 8) | (1 << 10) | (3 << 12) | ((BARE_TG0) << 14))
#define BARE_TCR_EL1_BASE (BARE_TCR_COMMON | (1 << 23) | ((BARE_DS) << 59))
#define BARE_TCR_EL2_BASE (BARE_TCR_COMMON | (1 << 23) | (1 << 31) | ((BARE_DS) << 32))
#define BARE_TCR_EL3_BASE (BARE_TCR_COMMON | (1 << 23) | (1 << 31) | ((BARE_DS) << 32))

#endif /* BARE_AARCH64_MMU */

.section .text.boot, "ax", %progbits
SYM_FUNC_START(bare_start)
    /* Use the stack of the current exception level selected by the QEMU board. */
    msr daifset, #0xf
    msr spsel, #1
    ldr x9, =bare_stack_top
    mov sp, x9

    /* Enable FP/NEON (and SVE when implemented) at the current exception level. */
    mrs x9, id_aa64pfr0_el1
    ubfx x9, x9, #32, #4
    mrs x10, CurrentEL
    lsr x10, x10, #2
    cmp x10, #3
    b.eq 10f
    cmp x10, #2
    b.eq 7f
    mrs x10, cpacr_el1
    orr x10, x10, #(3 << 20)
    cbz x9, 8f
    orr x10, x10, #(3 << 16)
8:
    msr cpacr_el1, x10
    isb
    b 9f
7:
    mrs x10, cptr_el2
    bic x10, x10, #(1 << 10)
    cbz x9, 8f
    bic x10, x10, #(1 << 8)
8:
    msr cptr_el2, x10
    isb
    b 9f
10:
    mrs x10, cptr_el3
    bic x10, x10, #(1 << 10)
    cbz x9, 8f
    orr x10, x10, #(1 << 8)
8:
    msr cptr_el3, x10
    isb
9:

#ifdef BARE_AARCH64_MMU
    /* Zero all translation tables in .bss.boot. */
    ldr x10, =bare_pt_root
    ldr x11, =(BARE_PT_SIZE * BARE_PT_COUNT)
    add x12, x10, x11
1:
    stp xzr, xzr, [x10], #16
    cmp x10, x12
    b.lo 1b

    /* Chain upper table levels: table[i][0] -> table[i + 1]. */
    ldr x10, =bare_pt_root
#if BARE_PT_COUNT >= 2
    ldr x11, =BARE_PT_SIZE
    add x12, x10, x11
    orr x13, x12, #BARE_DESC_TABLE
    str x13, [x10]
    mov x10, x12
#endif
#if BARE_PT_COUNT >= 3
    add x12, x10, x11
    orr x13, x12, #BARE_DESC_TABLE
    str x13, [x10]
    mov x10, x12
#endif

    /* Identity-map 0..1 GiB as Device-nGnRnE and 1..2 GiB as Normal WB-RA-WA. */
    mov x11, #0
    ldr x12, =(1 << BARE_BLOCK_SHIFT)
    mov x13, #BARE_DEV_BLOCKS
    ldr x14, =BARE_DESC_DEV_BLOCK
2:
    orr x15, x11, x14
    str x15, [x10], #8
    add x11, x11, x12
    subs x13, x13, #1
    b.ne 2b

    mov x13, #BARE_RAM_BLOCKS
    ldr x14, =BARE_DESC_RAM_BLOCK
3:
    orr x15, x11, x14
    str x15, [x10], #8
    add x11, x11, x12
    subs x13, x13, #1
    b.ne 3b

    dsb ishst

    /* Read physical address range from ID_AA64MMFR0_EL1.PARange [3:0]. */
    mrs x10, id_aa64mmfr0_el1
    and x10, x10, #0x7
    ldr x11, =BARE_MAIR_VALUE
    ldr x12, =bare_pt_root

    mrs x13, CurrentEL
    lsr x13, x13, #2
    cmp x13, #3
    b.eq 11f
    cmp x13, #2
    b.eq 4f

    /* EL1 MMU setup. */
    msr mair_el1, x11
    ldr x14, =BARE_TCR_EL1_BASE
    orr x14, x14, x10, lsl #32
    msr tcr_el1, x14
    msr ttbr0_el1, x12
    isb
    tlbi vmalle1
    dsb sy
    isb
    mrs x14, sctlr_el1
    orr x14, x14, #(1 << 0)
    orr x14, x14, #(1 << 2)
    orr x14, x14, #(1 << 12)
    msr sctlr_el1, x14
    isb
    b 5f

4:
    /* EL2 (non-VHE) MMU setup. */
    msr mair_el2, x11
    ldr x14, =BARE_TCR_EL2_BASE
    orr x14, x14, x10, lsl #16
    msr tcr_el2, x14
    msr ttbr0_el2, x12
    isb
    tlbi alle2
    dsb sy
    isb
    mrs x14, sctlr_el2
    orr x14, x14, #(1 << 0)
    orr x14, x14, #(1 << 2)
    orr x14, x14, #(1 << 12)
    msr sctlr_el2, x14
    isb
    b 5f

11:
    /* EL3 (Secure Monitor) MMU setup. */
    msr mair_el3, x11
    ldr x14, =BARE_TCR_EL3_BASE
    orr x14, x14, x10, lsl #16
    msr tcr_el3, x14
    msr ttbr0_el3, x12
    isb
    tlbi alle3
    dsb sy
    isb
    mrs x14, sctlr_el3
    orr x14, x14, #(1 << 0)
    orr x14, x14, #(1 << 2)
    orr x14, x14, #(1 << 12)
    msr sctlr_el3, x14
    isb

5:
#endif /* BARE_AARCH64_MMU */

#if defined(BARE_MODE_ID) && (BARE_MODE_ID == BARE_MODE_USER)
    /* Drop from EL1 to EL0t via eret. */
    ldr x9, =bare_stack_top
    msr sp_el0, x9
    msr spsr_el1, xzr
    ldr x9, =BARE_ENTRY
    msr elr_el1, x9
    eret
#else
    bl BARE_ENTRY
6:
    wfi
    b 6b
#endif
SYM_FUNC_END(bare_start)
.ltorg

#ifdef BARE_AARCH64_MMU
.section .bss.boot, "aw", %nobits
.balign BARE_PT_ALIGN
bare_pt_root:
    .space BARE_PT_SIZE * BARE_PT_COUNT
#endif

BARE_METAL_NOTE
SYM_GNU_NOTES
