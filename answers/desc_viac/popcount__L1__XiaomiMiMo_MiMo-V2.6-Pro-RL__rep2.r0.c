/* popcount: vectors counts[i] = number of 1-bits in a[i] (64-bit words).
 *
 * Plain C11, no headers needed. Uses the standard SWAR bit-parallel
 * population count, which is branchless and lets gcc vectorize the loop
 * with plain SSE2/AVX integer operations.
 */

void popcount(long n, const unsigned long *a, long *counts)
{
    long i;

    for (i = 0; i < n; ++i) {
        unsigned long x = a[i];

        /* count within each 2-bit field */
        x = x - ((x >> 1) & 0x5555555555555555UL);

        /* count within each 4-bit field */
        x = (x & 0x3333333333333333UL) + ((x >> 2) & 0x3333333333333333UL);

        /* count within each 8-bit field (byte), values 0..8, no carry */
        x = (x + (x >> 4)) & 0x0F0F0F0F0F0F0F0FUL;

        /* sum pairs of bytes into bytes 0,2,4,6 (values 0..16) */
        x = (x + (x >> 8)) & 0x00FF00FF00FF00FFUL;

        /* sum pairs of those into 16-bit words 0 and 2 (values 0..32) */
        x = (x + (x >> 16)) & 0x0000FFFF0000FFFFUL;

        /* sum the two halves into the low word (values 0..64) */
        x = (x + (x >> 32)) & 0x00000000FFFFFFFFUL;

        counts[i] = (long)x;
    }
}
