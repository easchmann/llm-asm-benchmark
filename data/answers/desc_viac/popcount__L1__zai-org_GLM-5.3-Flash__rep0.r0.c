#include <stdint.h>

void popcount(long n, const unsigned long *a, long *counts)
{
    for (long i = 0; i < n; i++) {
        uint64_t x = (uint64_t)a[i];

        /* SWAR (SIMD-within-a-register) popcount, 64-bit */
        x = x - ((x >> 1) & 0x5555555555555555ULL);
        x = (x & 0x3333333333333333ULL) + ((x >> 2) & 0x3333333333333333ULL);
        x = (x + (x >> 4)) & 0x0f0f0f0f0f0f0f0fULL;
        x = x + (x >> 8);
        x = x + (x >> 16);
        x = x + (x >> 32);

        counts[i] = (long)(x & 0x7fULL);
    }
}
