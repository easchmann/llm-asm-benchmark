#include <limits.h>

/* SWAR bit-popcount for a 64-bit word.
   x86-64 Linux: unsigned long is exactly 64 bits (ULP == 64). */
static unsigned long long popcount64(unsigned long v)
{
#if ULLONG_MAX == 0xFFFFFFFFFFFFFFFFUL && ULONG_MAX == 0xFFFFFFFFFFFFFFFFUL
    unsigned long long x = (unsigned long long)v;
    /* 64-bit SWAR popcount */
    const unsigned long long m1  = 0x5555555555555555ULL;
    const unsigned long long m2  = 0x3333333333333333ULL;
    const unsigned long long m4  = 0x0F0F0F0F0F0F0F0FULL;
    const unsigned long long h01 = 0x0101010101010101ULL;
    x -= (x >> 1) & m1;                    /* pairs */
    x = (x & m2) + ((x >> 2) & m2);        /* nibbles (4-bit sums) */
    x = (x + (x >> 4)) & m4;               /* bytes (8-bit sums) */
    return (x * h01) >> 56;                /* sum of 8 bytes */
#else
    /* Portable fallback: count bit by bit */
    unsigned long x = v;
    long c = 0;
    while (x) {
        x &= x - 1;
        c++;
    }
    return (unsigned long long)c;
#endif
}

void popcount(long n, const unsigned long *a, long *counts)
{
    for (long i = 0; i < n; i++) {
        counts[i] = (long)popcount64(a[i]);
    }
}
