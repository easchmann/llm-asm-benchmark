/*
 * popcount.c
 *
 * void popcount(long n, const unsigned long *a, long *counts)
 *
 * Computes, for i in [0, n):
 *     counts[i] = number of set bits in a[i]
 *
 * Plain C11, no headers, no inline assembly, no intrinsics.
 * unsigned long is 64-bit on x86-64 Linux (LP64), and the SWAR
 * constants below assume that width.
 */

void popcount(long n, const unsigned long *a, long *counts)
{
    long i;

    for (i = 0; i < n; i++) {
        unsigned long v = a[i];

        /*
         * SWAR (SIMD Within A Register) bit population count:
         * accumulate per-2, per-4, per-8 ... bit counts, ending with
         * the total in the low byte.
         */
        v = v - ((v >> 1) & 0x5555555555555555UL);
        v = (v & 0x3333333333333333UL) + ((v >> 2) & 0x3333333333333333UL);
        v = (v + (v >> 4)) & 0x0F0F0F0F0F0F0F0FUL;
        v = v + (v >> 8);
        v = v + (v >> 16);
        v = v + (v >> 32);

        counts[i] = (long)(v & 0xFFUL);   /* result is 0..64 */
    }
}
