/* popcount.c
 *
 * For each i in [0, n), counts[i] is set to the number of 1-bits
 * in a[i].
 *
 * Uses the classic SWAR (SIMD within a register) bit-parallel
 * technique, which is portable plain C and needs neither inline
 * assembly nor intrinsics.  On x86-64 Linux an unsigned long is
 * 64 bits wide.
 */

void popcount(long n, const unsigned long *a, long *counts)
{
    long i;

    for (i = 0; i < n; i++)
    {
        unsigned long x = a[i];

        /* 2-bit partial sums */
        x = x - ((x >> 1) & 0x5555555555555555UL);
        /* 4-bit partial sums */
        x = (x & 0x3333333333333333UL) + ((x >> 2) & 0x3333333333333333UL);
        /* 8-bit partial sums */
        x = (x + (x >> 4)) & 0x0F0F0F0F0F0F0F0FUL;
        /* add all eight bytes together via multiply; result in top byte */
        x = (x * 0x0101010101010101UL) >> 56;

        counts[i] = (long)x;
    }
}
