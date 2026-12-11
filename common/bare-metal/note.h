#ifndef COMMON_BARE_METAL_NOTE_H
#define COMMON_BARE_METAL_NOTE_H

/*
 * Bare-metal ELF PT_NOTE interface contract.
 *
 * Every bare-metal startup object (common/bare-metal/{x86_64,aarch64,riscv}.S)
 * emits this allocated ELF note section so tools such as scripts/run.py can
 * distinguish a bare-metal image from a static user-mode ELF solely from the
 * binary itself (without relying on file paths, directory names, or symbols
 * that strip(1) could remove).
 *
 * Binary layout (standard Elf32_Nhdr / Elf64_Nhdr, 4-byte aligned):
 *   +0x00  uint32  n_namesz = BARE_NOTE_NAMESZ (5: "BARE\0")
 *   +0x04  uint32  n_descsz = BARE_NOTE_DESCSZ (4: one uint32 mode ID)
 *   +0x08  uint32  n_type   = BARE_NOTE_TYPE   (1: privilege mode record)
 *   +0x0c  char[8] name     = "BARE\0" padded to 4-byte boundary
 *   +0x14  uint32  desc     = BARE_MODE_ID     (kernel or hypervisor)
 */

/* Privilege mode IDs stored in the 32-bit note descriptor (passed via -DBARE_MODE_ID=...). */
#define BARE_MODE_KERNEL 1      /* EL1 / S-mode / Ring 0 kernel privilege */
#define BARE_MODE_HYPERVISOR 2  /* EL2 / HS-mode / Ring 0 + SVM/VMX hypervisor privilege */
#define BARE_MODE_SECURE 3      /* AArch64 Secure EL3 (Secure Monitor) */
#define BARE_MODE_MACHINE 4     /* RISC-V M-mode (-bios none, no OpenSBI) */
#define BARE_MODE_USER 5        /* EL0 / U-mode / Ring 3 unprivileged entry */

/* ELF note header constants shared with scripts/run.py:inspect_elf(). */
#define BARE_NOTE_OWNER "BARE"  /* Vendor/owner namespace string (null-terminated in ELF) */
#define BARE_NOTE_NAMESZ 5      /* sizeof("BARE") including trailing NUL byte */
#define BARE_NOTE_DESCSZ 4      /* Size of the uint32 BARE_MODE_ID payload in bytes */
#define BARE_NOTE_TYPE 1        /* Note record type identifying bare-metal privilege mode */

/* clang-format off */
#ifdef __ASSEMBLER__

/* Default to kernel privilege when assembled directly without bare-metal.cmake. */
#ifndef BARE_MODE_ID
#define BARE_MODE_ID BARE_MODE_KERNEL
#endif

/*
 * Emit .note.bare-metal as an allocated ("a") ELF note (%note) so the linker
 * places it in a PT_NOTE program header that survives strip(1).
 * Kept alive by KEEP(*(.note.bare-metal)) in common/bare-metal/layout.ld.
 */
#define BARE_METAL_NOTE                                       \
    .section .note.bare-metal, "a", %note;                    \
    .balign 4;                                                \
    .long BARE_NOTE_NAMESZ, BARE_NOTE_DESCSZ, BARE_NOTE_TYPE; \
    .asciz BARE_NOTE_OWNER;                                   \
    .balign 4;                                                \
    .long BARE_MODE_ID;                                       \
    .balign 4

#endif /* __ASSEMBLER__ */
/* clang-format on */

#endif /* COMMON_BARE_METAL_NOTE_H */
