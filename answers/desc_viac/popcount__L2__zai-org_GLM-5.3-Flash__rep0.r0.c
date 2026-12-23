#include <math.h>

/* SWAR popcount for a 64-bit value (unsigned long is 64-bit on x86-64 Linux) */
static unsigned long popcount64(unsigned long x)
{
    /* Pairs of bits: replace each 2-bit field with its bit-sum (0..2) */
    x = x - ((x >> 1) & 0x5555555555555555UL);
    /* 2-bit fields -> 4-bit fields (0..4) */
    x = (x & 0x3333333333333333UL) + ((x >> 2) & 0x3333333333333333UL);
    /* 4-bit fields -> 8-bit fields (0..8) */
    x = (x + (x >> 4)) & 0x0F0F0F0F0F0F0F0FUL;
    /* Sum the 8 bytes of the value */
    return (unsigned long)((x * 0x0101010101010101UL) >> 56);
}

void popcount(long n, const unsigned long *a, long *counts)
{
    long i;
    for (i = 0; i < n; i++) {
        counts[i] = (long)popcount64(a[i]);
    }
}
