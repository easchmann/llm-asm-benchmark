#include <stdint.h>

static unsigned long popcount64(unsigned long x)
{
    /* SWAR popcount: works for any 64-bit unsigned long.
       Use computed masks so the code is endian/size friendly
       while still assuming 64-bit unsigned long as specified. */
    const unsigned long m1 = 0x5555555555555555UL;
    const unsigned long m2 = 0x3333333333333333UL;
    const unsigned long m4 = 0x0f0f0f0f0f0f0f0fUL;
    const unsigned long h01 = 0x0101010101010101UL;

    x -= (x >> 1) & m1;
    x = (x & m2) + ((x >> 2) & m2);
    x = (x + (x >> 4)) & m4;
    return (x * h01) >> 56;
}

void popcount(long n, const unsigned long *a, long *counts)
{
    for (long i = 0; i < n; ++i) {
        counts[i] = (long)popcount64(a[i]);
    }
}
