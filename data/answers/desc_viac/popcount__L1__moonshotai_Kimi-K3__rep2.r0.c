/*
 * popcount: compute the number of 1-bits in each 64-bit element of a[]
 * and store the results (0..64) in counts[].
 *
 * Uses the classic SWAR (SIMD within a register) technique:
 * count bits in parallel 2-bit fields, then 4-bit, then 8-bit,
 * then horizontally sum the 8 byte-counters.
 *
 * Plain C11, no intrinsics, no inline assembly, no library includes.
 */

void popcount(long n, const unsigned long *a, long *counts)
{
    const unsigned long m1 = 0x5555555555555555UL; /* 0101...01 */
    const unsigned long m2 = 0x3333333333333333UL; /* 0011...0011 */
    const unsigned long m4 = 0x0F0F0F0F0F0F0F0FUL; /* 00001111... */
    long i;

    for (i = 0; i < n; i++) {
        unsigned long x = a[i];

        /* count bits within each 2-bit field */
        x = x - ((x >> 1) & m1);
        /* count bits within each 4-bit field */
        x = (x & m2) + ((x >> 2) & m2);
        /* count bits within each 8-bit field (each byte now holds 0..8) */
        x = (x + (x >> 4)) & m4;
        /* sum the eight byte counters into the low byte */
        x = x + (x >> 8);
        x = x + (x >> 16);
        x = x + (x >> 32);
        /* total popcount (0..64) now sits in the low 7 bits */
        counts[i] = (long)(x & 0x7FUL);
    }
}
