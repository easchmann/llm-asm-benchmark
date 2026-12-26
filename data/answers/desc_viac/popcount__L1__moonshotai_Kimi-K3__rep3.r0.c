/* popcount.c
 *
 * For each element a[i], compute the number of set bits and store the
 * result in counts[i].
 *
 * Uses the classic SWAR (SIMD within a register) bit-counting technique,
 * which is plain C11 and requires no headers, intrinsics, or assembly.
 * On x86-64 Linux, unsigned long is 64 bits.
 */

void popcount(long n, const unsigned long *a, long *counts)
{
    for (long i = 0; i < n; i++) {
        unsigned long x = a[i];

        /* Count bits pairwise: each 2-bit field holds the count of its bits. */
        x = x - ((x >> 1) & 0x5555555555555555UL);

        /* Sum adjacent 2-bit counts into 4-bit fields. */
        x = (x & 0x3333333333333333UL) + ((x >> 2) & 0x3333333333333333UL);

        /* Sum adjacent 4-bit counts into 8-bit fields. */
        x = (x + (x >> 4)) & 0x0F0F0F0F0F0F0F0FUL;

        /* Sum all eight byte counts into the top byte, then extract it. */
        x = (x * 0x0101010101010101UL) >> 56;

        counts[i] = (long)x;
    }
}
