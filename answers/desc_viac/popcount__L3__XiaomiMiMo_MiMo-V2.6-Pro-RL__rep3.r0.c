/* popcount.c
 *
 * Counts, for each element a[i], the number of set bits among its 64 bits
 * and writes that count into counts[i].
 *
 * Implementation: branch-free SWAR (bit-parallel) population count.
 * Plain C11, no external headers, no inline assembly, no SIMD intrinsics.
 */

void popcount(long n, const unsigned long *a, long *counts)
{
    long i;

    for (i = 0; i < n; ++i) {
        unsigned long x = a[i];

        /* Map 2-bit chunks (00,01,10,11) to the count of set bits. */
        x = x - ((x >> 1) & 0x5555555555555555UL);

        /* Combine adjacent pairs of 2-bit counts into 4-bit counts. */
        x = (x & 0x3333333333333333UL) + ((x >> 2) & 0x3333333333333333UL);

        /* Combine groups into 8-bit counts. The value 0xFF has at most 8
         * bits, so a single nibble-add per byte (carry masked away) suffices. */
        x = (x + (x >> 4)) & 0x0F0F0F0F0F0F0F0FUL;

        /* Each byte now holds a partial sum; accumulate all 8 counts into
         * the most significant byte and take it. */
        counts[i] = (long)((x * 0x0101010101010101UL) >> 56);
    }
}
