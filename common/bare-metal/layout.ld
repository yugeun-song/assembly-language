ENTRY(bare_start)

SECTIONS
{
    . = bare_load_address;
    .text : { KEEP(*(.text.boot)) *(.text .text.*) }
    .note.pvh : { KEEP(*(.note.pvh)) }
    .rodata : { *(.rodata .rodata.*) *(.srodata .srodata.*) }

    . = ALIGN(4096);
    .data : { *(.data .data.*) *(.sdata .sdata.*) }
    .bss (NOLOAD) :
    {
        *(.bss .bss.*) *(.sbss .sbss.*) *(COMMON)
        . = ALIGN(16);
        . += 16K;
        bare_stack_top = .;
    }
}
