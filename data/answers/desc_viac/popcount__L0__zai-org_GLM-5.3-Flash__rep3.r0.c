#include <math.h>  /* not needed computationally; included as the only permitted header */

/*
 * SWAR (SIMD-within-a-register) 64-bit population count.
 * Uses only portable bit operations -- no builtins, no intrinsics.
 *
 * On x86-64 Linux (LP64) `unsigned long` is exactly 64 bits.
 */
static unsigned long popcnt64(unsigned long v)
{
    const unsigned long M1 = 0x5555555555555555UL; /* pairs:   0101... */
    const unsigned long M2 = 0x3333333333333333UL; /* quads:   0011... */
    const unsigned long M4 = 0x0f0f0f0f0f0f0f0fUL; /* bytes:   00001111... */

    v = v - ((v >> 1) & M1);            /* 2-bit sums */
    v = (v & M2) + ((v >> 2) & M2);     /* 4-bit sums */
    v = (v + (v >> 4)) & M4;            /* 8-bit sums (each byte <= 8) */

    /* Sum the 8 byte-counts; each byte is <= 8, so totals easily fit. */
    v += v >> 8;
    v += v >> 16;
    v += v >> 32;

    /* Only bits 0..6 carry the final count (0..64); mask to be exact. */
    return v & 0x7fUL;
}

void popcount(long n, const unsigned long *a, long *counts)
{
    for (long i = 0; i < n; i++) {
        counts[i] = (long)popcnt64(a[i]);
    }
}
