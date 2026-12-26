/* popcount.c
 *
 * Computes the number of set bits in each 64-bit element of a[]
 * using a portable branch-free SWAR (SIMD-within-a-register) algorithm.
 */

void popcount(long n, const unsigned long *a, long *counts)
{
    for (long i = 0; i < n; i++) {
        unsigned long x = a[i];

        /* Count bits in each 2-bit field. */
        x -= (x >> 1) & 0x5555555555555555UL;

        /* Sum adjacent 2-bit counts into 4-bit fields. */
        x = (x & 0x3333333333333333UL) + ((x >> 2) & 0x3333333333333333UL);

        /* Sum adjacent 4-bit counts into 8-bit fields (max 8 per byte,
           so no carry across byte boundaries). */
        x = (x + (x >> 4)) & 0x0F0F0F0F0F0F0F0FUL;

        /* Horizontal sum of the 8 byte counts lands in the top byte. */
        counts[i] = (long)((x * 0x0101010101010101UL) >> 56);
    }
}
