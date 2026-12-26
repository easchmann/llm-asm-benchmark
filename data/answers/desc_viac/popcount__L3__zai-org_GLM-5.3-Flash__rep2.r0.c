/* call-id: 399828 */
/*
 * popcount: for each of the n 64-bit values in a, count the number of set
 * bits and store the result (0..64) in the corresponding element of counts.
 *
 * Uses the classic SWAR (SIMD Within A Register) bit tricks, implemented in
 * plain portable C11 with no intrinsics or inline assembly.
 */

void popcount(long n, const unsigned long *a, long *counts)
{
    long i;

    for (i = 0; i < n; i++) {
        unsigned long v = a[i];

        /* Pairwise counts: 2-bit fields hold counts of bits in each pair. */
        v = v - ((v >> 1) & 0x5555555555555555UL);

        /* Combine pairs into 4-bit nibble counts. */
        v = (v & 0x3333333333333333UL) + ((v >> 2) & 0x3333333333333333UL);

        /* Combine nibbles into byte counts (4-bit fields, each <= 8). */
        v = (v + (v >> 4)) & 0x0F0F0F0F0F0F0F0FUL;

        /* Sum the 8 byte-counts into the top byte via multiply, then shift. */
        v = (v * 0x0101010101010101UL) >> 56;

        counts[i] = (long)v;
    }
}
