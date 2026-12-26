/* popcount.c
 *
 * For every element of a, count how many of its 64 bits are set and
 * store the count in the same position of counts.
 *
 * Uses the classic SWAR (SIMD Within A Register) bit-counting technique
 * in plain C11. unsigned long is 64-bit on the target (x86-64 Linux).
 */

void popcount(long n, const unsigned long *a, long *counts)
{
    for (long i = 0; i < n; i++) {
        unsigned long x = a[i];

        /* Pairwise counts: put counts of 2-bit groups into 2-bit fields. */
        x = x - ((x >> 1) & 0x5555555555555555UL);

        /* Counts of 4-bit groups. */
        x = (x & 0x3333333333333333UL) + ((x >> 2) & 0x3333333333333333UL);

        /* Counts of 8-bit groups. */
        x = (x + (x >> 4)) & 0x0f0f0f0f0f0f0f0fUL;

        /* Sum the 8 byte-counts into the top byte, then extract it.
         * Each byte holds at most 8, so no overflow of any byte occurs. */
        x = (x * 0x0101010101010101UL) >> 56;

        counts[i] = (long)x;
    }
}
