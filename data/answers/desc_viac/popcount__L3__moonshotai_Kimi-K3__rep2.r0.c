/* popcount.c
 *
 * Counts the number of set bits in each element of a (64-bit unsigned long)
 * and stores the result in the corresponding element of counts.
 *
 * Uses the classic SWAR (SIMD within a register) bit-parallel algorithm,
 * which is plain C11 and needs no inline assembly, intrinsics, or builtins.
 */

static int popcount64(unsigned long x)
{
    /* 2-bit partial sums */
    x = x - ((x >> 1) & 0x5555555555555555UL);
    /* 4-bit partial sums */
    x = (x & 0x3333333333333333UL) + ((x >> 2) & 0x3333333333333333UL);
    /* 8-bit partial sums */
    x = (x + (x >> 4)) & 0x0F0F0F0F0F0F0F0FUL;
    /* fold into a single count */
    x = x + (x >> 8);
    x = x + (x >> 16);
    x = x + (x >> 32);
    return (int)(x & 0x7FUL);
}

void popcount(long n, const unsigned long *a, long *counts)
{
    long i;

    for (i = 0; i < n; i++)
        counts[i] = (long)popcount64(a[i]);
}
