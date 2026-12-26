/*
 * popcount.c
 *
 * Plain C11 implementation for x86-64 Linux (unsigned long is 64 bits).
 *
 * void popcount(long n, const unsigned long *a, long *counts);
 *
 *   counts[i] = number of 1-bits in a[i], for i = 0 .. n-1.
 *
 * No inline assembly, no SIMD intrinsics, no standard library headers needed.
 * The bit count is computed with a branch-free SWAR bit-twiddling routine
 * (Hacker's Delight, section 5-1), which uses only shifts, adds and masks.
 */

static inline long count_bits64(unsigned long x)
{
    /*
     * Step 1: every 2-bit field of x ends up holding the population count
     *         of those two bits (value 0..2).
     *         x - ((x >> 1) & 0x55..) computes (hi bit + lo bit) per field.
     */
    x = x - ((x >> 1) & 0x5555555555555555UL);

    /*
     * Step 2: add neighbouring 2-bit fields together, giving 4-bit fields
     *         holding 0..4.
     */
    x = (x & 0x3333333333333333UL) + ((x >> 2) & 0x3333333333333333UL);

    /*
     * Step 3: add neighbouring nibbles; after masking, the low nibble of
     *         each byte holds the number of 1-bits in that byte (0..8).
     */
    x = (x + (x >> 4)) & 0x0F0F0F0F0F0F0F0FUL;

    /*
     * Step 4: multiply by 0x0101..01 to accumulate all eight byte counts
     *         into the most significant byte, then extract it.
     *         The maximum result is 64, which fits in a long.
     */
    return (long)((x * 0x0101010101010101UL) >> 56);
}

void popcount(long n, const unsigned long *a, long *counts)
{
    long i = 0;

    /* Main loop, unrolled by 4 to reduce loop overhead. */
    for (; i + 3 < n; i += 4) {
        counts[i + 0] = count_bits64(a[i + 0]);
        counts[i + 1] = count_bits64(a[i + 1]);
        counts[i + 2] = count_bits64(a[i + 2]);
        counts[i + 3] = count_bits64(a[i + 3]);
    }

    /* Remainder elements (0..3 of them). */
    for (; i < n; ++i) {
        counts[i] = count_bits64(a[i]);
    }
}
