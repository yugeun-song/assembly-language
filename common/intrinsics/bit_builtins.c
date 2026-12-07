#include <assert.h>
#include <inttypes.h>
#include <stdint.h>
#include <stdio.h>

/* compiler extension: GCC/Clang __builtin_* (no header, not MSVC) */

static uint32_t count_leading_zeros_u64(uint64_t value)
{
    if (value == 0) {
        return 64U;
    }
    return (uint32_t)__builtin_clzll(value);
}

static uint32_t count_trailing_zeros_u64(uint64_t value)
{
    if (value == 0) {
        return 64U;
    }
    return (uint32_t)__builtin_ctzll(value);
}

static uint32_t count_set_bits_u64(uint64_t value)
{
    return (uint32_t)__builtin_popcountll(value);
}

static uint64_t swap_bytes_u64(uint64_t value)
{
    return __builtin_bswap64(value);
}

int main(void)
{
    const uint64_t sample = 0x0010203040506080ULL;
    const uint32_t clz = count_leading_zeros_u64(sample);
    const uint32_t ctz = count_trailing_zeros_u64(sample);
    const uint32_t popcnt = count_set_bits_u64(sample);
    const uint64_t swapped = swap_bytes_u64(sample);

    printf("sample  : 0x%016" PRIX64 "\n", sample);
    printf("clz     : %u\n", clz);
    printf("ctz     : %u\n", ctz);
    printf("popcnt  : %u\n", popcnt);
    printf("bswap64 : 0x%016" PRIX64 "\n", swapped);

    assert(clz == 11U);
    assert(ctz == 7U);
    assert(popcnt == 10U);
    assert(swapped == 0x8060504030201000ULL);
    return 0;
}
