#include "common/linkage.h"

.section .text.boot, "ax", %progbits
SYM_FUNC_START(bare_start)
    /* Preserve the hart ID and device tree pointer passed by OpenSBI in a0 and a1. */
    csrci sstatus, 2
    csrw sie, zero
    la sp, bare_stack_top
    call BARE_ENTRY
1:
    wfi
    j 1b
SYM_FUNC_END(bare_start)

SYM_GNU_NOTES
