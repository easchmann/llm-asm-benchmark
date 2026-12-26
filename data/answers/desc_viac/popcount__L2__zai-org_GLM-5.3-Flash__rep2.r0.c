#include <math.h>

/* SWAR bit-count for a single 64-bit word, using no intrinsics or inline asm. */
static unsigned long popcount64(unsigned long x)
{
    /* Pairwise counts: 2 bits per field. */
    x = x - ((x >> 1) & 0x5555555555555555UL);
    /* 4-bit fields. */
    x = (x & 0x3333333333333333UL) + ((x >> 2) & 0x3333333333333333UL);
    /* 8-bit fields. */
    x = (x + (x >> 4)) & 0x0f0f0f0f0f0f0f0fUL;
    /* Fold to a full 64-bit sum in the low byte (max value 64 fits in 7 bits). */
    x = x + (x >> 8);
    x = x + (x >> 16);
    x = x + (x >> 32);
    return x & 0x7fUL;
}

void popcount(long n, const unsigned long *a, long *counts)
{
    long i;

    for (i = 0; i < n; i++) {
        counts[i] = (long)popcount64(a[i]);
    }
}
