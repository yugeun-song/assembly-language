#ifndef COMMON_LINKAGE_H
#define COMMON_LINKAGE_H

#if defined(__APPLE__)
#define ASM_SYM(name) _##name
#elif defined(__ELF__) || defined(_WIN32)
#define ASM_SYM(name) name
#else
#error "unsupported object format (need Mach-O, PE/COFF, or ELF)"
#endif

/* clang-format off */
#if defined(__ASSEMBLER__)

#if defined(__x86_64__) && defined(__CET__) && (__CET__ & 1)
#define SYM_LANDING_PAD endbr64
#elif defined(__aarch64__) && defined(__ARM_FEATURE_BTI_DEFAULT) && __ARM_FEATURE_BTI_DEFAULT
#define SYM_LANDING_PAD bti c
#else
#define SYM_LANDING_PAD
#endif

#if defined(__APPLE__)
#define SYM_FUNC_START(name) \
    .globl ASM_SYM(name);      \
    .p2align 2;                \
ASM_SYM(name):                 \
    SYM_LANDING_PAD
#define SYM_FUNC_END(name)
#elif defined(_WIN32)
#define SYM_FUNC_START(name) \
    .globl ASM_SYM(name);      \
    .def ASM_SYM(name);        \
    .scl 2;                    \
    .type 32;                  \
    .endef;                    \
    .p2align 4;                \
ASM_SYM(name):                 \
    SYM_LANDING_PAD
#define SYM_FUNC_END(name)
#elif defined(__ELF__)
#define SYM_FUNC_START(name)      \
    .globl ASM_SYM(name);           \
    .type ASM_SYM(name), %function; \
    .p2align 2;                     \
ASM_SYM(name):                      \
    SYM_LANDING_PAD
#define SYM_FUNC_END(name) .size ASM_SYM(name), . - ASM_SYM(name)
#else
#error "unsupported object format (need Mach-O, PE/COFF, or ELF)"
#endif

#if defined(__ELF__) && defined(__x86_64__) && defined(__CET__)
#define SYM_GNU_NOTES                       \
    .section .note.GNU-stack, "", %progbits;  \
    .pushsection .note.gnu.property, "a";     \
    .p2align 3;                               \
    .long 4, 16, 5;                           \
    .asciz "GNU";                             \
    .long 0xc0000002, 4, (__CET__ & 3);       \
    .p2align 3;                               \
    .popsection
#elif defined(__ELF__) && defined(__aarch64__) && defined(__ARM_FEATURE_BTI_DEFAULT) && \
    __ARM_FEATURE_BTI_DEFAULT
#define SYM_GNU_NOTES                       \
    .section .note.GNU-stack, "", %progbits;  \
    .pushsection .note.gnu.property, "a";     \
    .p2align 3;                               \
    .long 4, 16, 5;                           \
    .asciz "GNU";                             \
    .long 0xc0000000, 4, 1;                   \
    .p2align 3;                               \
    .popsection
#elif defined(__ELF__)
#define SYM_GNU_NOTES .section .note.GNU-stack, "", %progbits
#elif defined(__APPLE__) || defined(_WIN32)
#define SYM_GNU_NOTES
#else
#error "unsupported object format (need Mach-O, PE/COFF, or ELF)"
#endif

#endif /* __ASSEMBLER__ */
/* clang-format on */

#endif /* COMMON_LINKAGE_H */
