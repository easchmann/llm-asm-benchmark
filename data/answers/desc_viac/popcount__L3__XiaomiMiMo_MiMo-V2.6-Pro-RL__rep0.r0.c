/*
 * popcount: bit-population counts for an array of 64-bit words.
 *
 * C11, gcc/x86-64 Linux.  No external symbols, no headers, no SIMD/asm:
 * the counting is done with the classic branch-free SWAR (SIMD Within A
 * Register) technique, which gcc lowers to plain scalar integer ops.
 *
 * void popcount(long n, const unsigned long *a, long *counts);
 */

/*
 * Compute the number of set bits of a 64-bit value using shifts, masks and
 * a single multiply (the "generic" Hacker's Delight / Wegner style SWAR
 * fold).  All arithmetic is unsigned, so every step is fully defined.
 */
static inline unsigned long bitcount64(unsigned long x)
{
    /* pairwise: 0..2 bit counts per 2-bit lane  */
    x = x - ((x >> 1) & 0x5555555555555555UL);
    /* add pairs: 0..4 bit counts per 4-bit lane  */
    x = (x & 0x3333333333333333UL) + ((x >> 2) & 0x3333333333333333UL);
    /* add nibbles: 0..8 bit counts per 8-bit lane */
    x = (x + (x >> 4)) & 0x0F0F0F0F0F0F0F0FUL;
    /* accumulate the eight byte counts into the topmost byte             */
    /* (x * 0x0101...01) == sum of the byte counts shifted by k*8 bits;   */
    /* the top byte therefore holds the total, which fits in [0, 64].     */
    return (x * 0x0101010101010101UL) >> 56;
}

void popcount(long n, const unsigned long *a, long *counts)
{
    long i;

    for (i = 0; i < n; ++i) {
        counts[i] = (long)bitcount64(a[i]);
    }
}
