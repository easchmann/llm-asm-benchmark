/*
 * popcount
 *
 * Counts the number of set bits in every element of a[] and stores the
 * per-element results in counts[].
 *
 *   counts[i] = sum_{b=0..63} ((a[i] >> b) & 1),   0 <= i < n
 *
 * Implementation notes:
 *   - Plain C11, no library headers, no inline assembly, no intrinsics.
 *   - Branch-free "SWAR" bit trick: it first collapses the bits pairwise,
 *     then into 4-bit groups, then into bytes, and finally sums the eight
 *     byte counts with one multiply.
 *   - unsigned long is 64-bit on x86-64 Linux, so each value fits in one
 *     64-bit word and 64 * 0x0101010101010101 cannot overflow the final
 *     byte total (the real total is at most 64).
 *   - gcc will typically recognize this pattern and, with -mpopcnt (or
 *     -march=...), emit a single popcnt instruction per load.
 */

void popcount(long n, const unsigned long *a, long *counts)
{
    long i;

    for (i = 0; i < n; ++i) {
        unsigned long x = a[i];

        /* x = count of bits in each 2-bit lane */
        x = x - ((x >> 1) & 0x5555555555555555UL);

        /* x = count of bits in each 4-bit lane */
        x = (x & 0x3333333333333333UL) + ((x >> 2) & 0x3333333333333333UL);

        /* x = count of bits in each byte (high nibbles are zero) */
        x = (x + (x >> 4)) & 0x0f0f0f0f0f0f0f0fUL;

        /* sum the eight byte counts into the most significant byte */
        counts[i] = (long)((x * 0x0101010101010101UL) >> 56);
    }
}
