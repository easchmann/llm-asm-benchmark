#include <stdint.h>

void popcount(long n, const unsigned long *a, long *counts)
{
    long i;
    for (i = 0; i < n; i++) {
        uint64_t x = (uint64_t)a[i];

        /* SWAR (SIMD-within-a-register) bit count:
           reduce 64 bits -> 32 pairwise sums -> 16 -> 8 -> 4. */
        x = x - ((x >> 1) & 0x5555555555555555ULL);
        x = (x & 0x3333333333333333ULL) + ((x >> 2) & 0x3333333333333333ULL);
        x = (x + (x >> 4)) & 0x0f0f0f0f0f0f0f0fULL;

        /* Now each byte holds the count of set bits in that byte (max 8).
           Sum the 8 bytes with a multiplication trick, then extract. */
        x = (x * 0x0101010101010101ULL) >> 56;

        counts[i] = (long)x;
    }
}
