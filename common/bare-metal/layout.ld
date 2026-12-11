/*
 * Standard bare-metal linker script for x86_64, aarch64, riscv32, and riscv64.
 *
 * ============================================================================
 * 1. Physical Base Addresses (managed in common/bare-metal/boards.json)
 * ============================================================================
 * Verified against QEMU 11.1.4 ('info mtree -f' with -m 1G). Every default
 * address avoids board MMIO and firmware-reserved regions and is 0x1000-aligned
 * (leading gap = 0x0). Override with BARE_LOAD_ADDRESS=0x... within
 * [load_min, load_max] (enforced by cmake/bare-metal.cmake from boards.json):
 *
 *   Arch    | Board       | Reserved regions (inclusive)      | Default load_address
 *   --------+-------------+-----------------------------------+---------------------
 *   x86_64  | q35 (PVH)   | [0x00000000, 0x000fffff] BIOS/VGA | 0x00000000_00100000
 *   aarch64 | virt        | [0x00000000, 0x3fffffff] MMIO     | 0x00000000_40080000
 *           |             | [0x40000000, 0x4007ffff] DTB gap  |
 *   riscv64 | virt + SBI  | [0x00000000, 0x7fffffff] MMIO     | 0x00000000_80200000
 *           |             | [0x80000000, 0x801fffff] OpenSBI  |
 *           |             | [0xbfe00000, 0xbfffffff] DTB      |
 *   riscv32 | virt + SBI  | [0x00000000, 0x7fffffff] MMIO     | 0x80400000
 *           |             | [0x80000000, 0x803fffff] OpenSBI  |
 *           |             | [0xbfe00000, 0xbfffffff] DTB      |
 *
 * ============================================================================
 * 2. Complete Physical Memory Layout (High Address at Top -> Low at Bottom)
 * ============================================================================
 *
 *   +-----------------------------------------------------------------------+
 *   | Segment 2: :data  (PT_LOAD, FLAGS = 0x6 = PF_R | PF_W)                |
 *   +-----------------------------------------------------------------------+
 *   | _end                     = bare_stack_top                             |
 *   | bare_stack_top           = _stack_bottom + 0x40000 (16-byte aligned)  |
 *   |   boot stack             fixed size: 0x40000 (256 KiB, grows down v)  |
 *   | _stack_bottom            = ALIGN(_bss_end, 0x10)                      |
 *   + - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - +
 *   : [Padding Gap 5] ALIGN(0x10)                                           :
 *   :   size = (0x10 - (_bss_end & 0xf)) & 0xf         ([0x0, 0xf] bytes)   :
 *   + - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - +
 *   | _bss_end                 = _bss_start + sizeof(.bss)                  |
 *   |   .bss, .sbss, COMMON    zero-initialized payload globals             |
 *   |   .bss.boot              startup page tables (aarch64 / riscv)        |
 *   | _bss_start               = ALIGN(_data_end, A)  (NOLOAD in ELF file)  |
 *   + - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - +
 *   : [Padding Gap 4] ALIGN(A), where A = max(0x1000, align(.bss.boot))     :
 *   :   A = 0x1000  (default, 4k-*, sv*): gap in [0x0, 0xfff]  bytes        :
 *   :   A = 0x4000  (aarch64 16k-*)     : gap in [0x0, 0x3fff] bytes        :
 *   :   A = 0x10000 (aarch64 64k-*)     : gap in [0x0, 0xffff] bytes        :
 *   + - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - +
 *   | _data_end                = _data_start + sizeof(.data)                |
 *   |   .data, .sdata          initialized writable data (x86_64 .data.boot |
 *   |                          page tables: 0x3000 4-lvl / 0x4000 5-lvl)    |
 *   | _data_start              = ALIGN(_note_end, 0x1000)                   |
 *   +-----------------------------------------------------------------------+
 *   : [Padding Gap 3] ALIGN(0x1000)                                         :
 *   :   size = (0x1000 - (_note_end & 0xfff)) & 0xfff  ([0x0, 0xfff] bytes) :
 *   :   separates RW- writable data page from R-- rodata/notes page         :
 *   +-----------------------------------------------------------------------+
 *   | Segment 1: :rodata (PT_LOAD, 0x4 = PF_R) + :note (PT_NOTE, 0x4)       |
 *   +-----------------------------------------------------------------------+
 *   | _note_end                = .note.bare-metal + 0x18                    |
 *   | .note.bare-metal         = .note.pvh + 0x14 (x86_64) or + 0x0 (other) |
 *   |                          fixed size: 0x18 (24 bytes, all arches)      |
 *   | [Padding Gap 2b]         0x0 bytes (always contiguous; 0x14 % 4 == 0) |
 *   | .note.pvh                = ALIGN(_rodata_end, 0x4)                    |
 *   |                          fixed size: 0x14 (x86_64) | 0x0 (other)      |
 *   + - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - +
 *   : [Padding Gap 2a] ALIGN(0x4)                                           :
 *   :   size = (0x4 - (_rodata_end & 0x3)) & 0x3       ([0x0, 0x3] bytes)   :
 *   + - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - +
 *   | _rodata_end              = _rodata_start + sizeof(.rodata)            |
 *   |   .rodata, .srodata      read-only constants (size varies)            |
 *   | _rodata_start            = ALIGN(_text_end, 0x1000)                   |
 *   +-----------------------------------------------------------------------+
 *   : [Padding Gap 1] ALIGN(0x1000)                                         :
 *   :   size = (0x1000 - (_text_end & 0xfff)) & 0xfff  ([0x0, 0xfff] bytes) :
 *   :   separates R-- rodata page from R-X code page                        :
 *   +-----------------------------------------------------------------------+
 *   | Segment 0: :text  (PT_LOAD, FLAGS = 0x5 = PF_R | PF_X)                |
 *   +-----------------------------------------------------------------------+
 *   | _text_end                = _text_start + sizeof(.text)                |
 *   |   .text, .text.*         payload code (size varies per payload)       |
 *   |   .text.boot             startup stub (fixed at base + 0x0)           |
 *   | bare_load_address + 0x0  [_text_start, bare_start]   (Lowest Address) |
 *   +-----------------------------------------------------------------------+
 *
 * ============================================================================
 * 3. Symbol Interface Summary
 * ============================================================================
 *   Inputs  : bare_start, bare_load_address
 *   Outputs : _text_start, _text_end, _rodata_start, _rodata_end,
 *             _data_start, _data_end, _bss_start, _bss_end,
 *             _stack_bottom, bare_stack_top, _end
 */

ENTRY(bare_start)

/*
 * Explicit ELF program headers keep code (R-X), rodata/notes (R--), and
 * data/bss (RW-) in separate segments instead of a single RWX LOAD segment.
 */
PHDRS
{
    text   PT_LOAD FLAGS(0x5); /* PF_R (0x4) | PF_X (0x1) */
    rodata PT_LOAD FLAGS(0x4); /* PF_R (0x4) */
    data   PT_LOAD FLAGS(0x6); /* PF_R (0x4) | PF_W (0x2) */
    note   PT_NOTE FLAGS(0x4); /* PF_R (0x4) */
}

SECTIONS
{
    /*
     * Base address: default per architecture from common/bare-metal/boards.json:
     *   x86_64  = 0x00100000
     *   aarch64 = 0x40080000
     *   riscv64 = 0x80200000
     *   riscv32 = 0x80400000
     * Override with BARE_LOAD_ADDRESS=0x...; always 0x1000-aligned (leading gap = 0x0).
     */
    . = bare_load_address;

    /*
     * .text:
     *   Address : bare_load_address + 0x0 (fixed hex per arch above)
     *   Padding : 0x0 bytes before .text.boot
     */
    .text : ALIGN(0x1000)
    {
        _text_start = .;
        KEEP(*(.text.boot))
        *(.text .text.*)
        _text_end = .;
    } :text

    /*
     * Padding Gap 1 (.text -> .rodata):
     *   Aligns up to next 0x1000 (4 KiB) page boundary.
     *   Gap size = (0x1000 - (_text_end & 0xfff)) & 0xfff  ([0x0, 0xfff] bytes).
     */
    . = ALIGN(0x1000);

    /*
     * .rodata:
     *   Address : ALIGN(_text_end, 0x1000) (offset >= +0x1000 from base)
     */
    .rodata : ALIGN(0x1000)
    {
        _rodata_start = .;
        *(.rodata .rodata.*)
        *(.srodata .srodata.*)
        _rodata_end = .;
    } :rodata

    /*
     * Padding Gap 2a (.rodata -> .note.pvh):
     *   Gap size = (0x4 - (_rodata_end & 0x3)) & 0x3  ([0x0, 0x3] bytes).
     * .note.pvh:
     *   Address : ALIGN(_rodata_end, 0x4)
     *   Size    : 0x14 bytes (x86_64 PVH entry note) | 0x0 bytes (other arches)
     */
    .note.pvh : ALIGN(0x4)
    {
        KEEP(*(.note.pvh))
    } :rodata :note

    /*
     * Padding Gap 2b (.note.pvh -> .note.bare-metal):
     *   Gap size = 0x0 bytes (.note.pvh size is always 0x14 or 0x0).
     * .note.bare-metal:
     *   Address : .note.pvh + 0x14 (x86_64) | ALIGN(_rodata_end, 0x4) (other)
     *   Size    : 0x18 bytes (fixed across all arches; see common/bare-metal/note.h)
     */
    .note.bare-metal : ALIGN(0x4)
    {
        KEEP(*(.note.bare-metal))
    } :rodata :note

    /*
     * Padding Gap 3 (.note.bare-metal -> .data):
     *   Aligns up to next 0x1000 (4 KiB) page boundary.
     *   Gap size = (0x1000 - (. & 0xfff)) & 0xfff  ([0x0, 0xfff] bytes).
     */
    . = ALIGN(0x1000);

    /*
     * .data:
     *   Address : ALIGN(_note_end, 0x1000)
     *   Contains initialized globals (.sdata on RISC-V) and x86_64 .data.boot
     *   page tables (0x3000 bytes for 4level, 0x4000 bytes for 5level).
     */
    .data : ALIGN(0x1000)
    {
        _data_start = .;
        *(.data .data.*)
        *(.sdata .sdata.*)
        _data_end = .;
    } :data

    /*
     * Padding Gap 4 (.data -> .bss):
     *   Alignment A = max(0x1000, max input section alignment in .bss).
     *   Gap size = (A - (_data_end & (A - 1))) & (A - 1):
     *     A = 0x1000  (default / 4k-* / sv*) : [0x0, 0xfff]  bytes
     *     A = 0x4000  (aarch64 16k-*)        : [0x0, 0x3fff] bytes
     *     A = 0x10000 (aarch64 64k-*)        : [0x0, 0xffff] bytes
     * .bss (NOLOAD):
     *   Address : ALIGN(_data_end, A)
     *   NOLOAD keeps zero-initialized data and page tables out of ELF disk size.
     */
    .bss (NOLOAD) : ALIGN(0x1000)
    {
        _bss_start = .;
        *(.bss .bss.*)
        *(.sbss .sbss.*)
        *(COMMON)
        _bss_end = .;

        /*
         * Padding Gap 5 (_bss_end -> _stack_bottom):
         *   Gap size = (0x10 - (_bss_end & 0xf)) & 0xf  ([0x0, 0xf] bytes).
         * Boot stack:
         *   _stack_bottom  = ALIGN(_bss_end, 0x10)
         *   Size           = 0x40000 bytes (256 KiB, fixed)
         *   bare_stack_top = _stack_bottom + 0x40000 (16-byte ABI aligned)
         */
        . = ALIGN(0x10);
        _stack_bottom = .;
        . += 0x40000;
        bare_stack_top = .;
    } :data

    /* _end = bare_stack_top = _stack_bottom + 0x40000 */
    _end = .;

    /* Drop host-only metadata while keeping DWARF .debug_* sections intact. */
    /DISCARD/ :
    {
        *(.comment)
        *(.eh_frame*)
        *(.note.GNU-stack)
    }
}
