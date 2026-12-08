#include "common/linkage.h"

.section .text.boot, "ax", %progbits
SYM_FUNC_START(bare_start)
    /* Use the stack of the current exception level selected by the QEMU board. */
    msr daifset, #0xf
    msr spsel, #1
    ldr x9, =bare_stack_top
    mov sp, x9
    bl BARE_ENTRY
1:
    wfi
    b 1b
SYM_FUNC_END(bare_start)
.ltorg

SYM_GNU_NOTES
