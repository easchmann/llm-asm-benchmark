#include <stdint.h>
#include <stdlib.h>

/* SWAR (SIMD-within-a-register) popcount for a 64-bit value. */
static unsigned long popcount64(unsigned long x)
{
    /* If unsigned long is exactly 64 bits we can use it directly.
       On the target platform (x86-64 Linux, LP64) this holds. */
    x = x - ((x >> 1) & 0x5555555555555555UL);
    x = (x & 0x3333333333333333UL) + ((x >> 2) & 0x3333333333333333UL);
    x = (x + (x >> 4)) & 0x0f0f0f0f0f0f0f0fUL;
    /* Multiply sums bytes together; high byte has the total count. */
    x = (x * 0x0101010101010101UL) >> 56;
    return x;
}

void popcount(long n, const unsigned long *a, long *counts)
{
    long i;
    for (i = 0; i < n; i++) {
        counts[i] = (long)popcount64(a[i]);
    }
}
