/*
 * popcount(long n, const unsigned long *a, long *counts)
 *
 * For each i in [0, n), counts[i] is set to the number of 1-bits
 * in the 64-bit value a[i].
 *
 * Plain C11, no inline assembly, no SIMD intrinsics.
 * Uses the classic SWAR (SIMD-within-a-register) bit-counting idiom,
 * which works on any 64-bit unsigned long with two's-complement
 * unsigned arithmetic (guaranteed for unsigned types in C11).
 */

static unsigned long popcount64(unsigned long x)
{
    /* 0x5555...55 = 0101...01 pattern: pair adjacent bits */
    const unsigned long m1 = 0x5555555555555555UL;
    /* 0x3333...33 = 0011...0011 pattern: pair adjacent 2-bit fields */
    const unsigned long m2 = 0x3333333333333333UL;
    /* 0x0f0f...0f pattern: pair adjacent 4-bit fields */
    const unsigned long m4 = 0x0F0F0F0F0F0F0F0FUL;
    /* 0x0101...01 pattern: used for the final horizontal sum */
    const unsigned long h01 = 0x0101010101010101UL;

    x -= (x >> 1) & m1;                          /* 2-bit sums  */
    x = (x & m2) + ((x >> 2) & m2);              /* 4-bit sums  */
    x = (x + (x >> 4)) & m4;                     /* 8-bit sums  */
    x = (x * h01) >> 56;                         /* sum all 8 bytes */
    return x;
}

void popcount(long n, const unsigned long *a, long *counts)
{
    for (long i = 0; i < n; i++) {
        counts[i] = (long)popcount64(a[i]);
    }
}
