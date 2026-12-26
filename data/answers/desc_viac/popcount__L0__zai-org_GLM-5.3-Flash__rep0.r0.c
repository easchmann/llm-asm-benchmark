#include <stdint.h>

void popcount(long n, const unsigned long *a, long *counts)
{
    for (long i = 0; i < n; i++) {
        uint64_t v = (uint64_t)a[i];

        /* SWAR popcount: 64-bit */
        v = v - ((v >> 1) & 0x5555555555555555ULL);
        v = (v & 0x3333333333333333ULL) + ((v >> 2) & 0x3333333333333333ULL);
        v = (v + (v >> 4)) & 0x0F0F0F0F0F0F0F0FULL;
        v = (v * 0x0101010101010101ULL) >> 56;

        counts[i] = (long)v;
    }
}
