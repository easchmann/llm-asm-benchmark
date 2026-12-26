/* popcount implementation: SWAR (SIMD-within-a-register) bit counting.
 * No standard library headers required. */

static long popcount64(unsigned long x)
{
    x = x - ((x >> 1) & 0x5555555555555555UL);
    x = (x & 0x3333333333333333UL) + ((x >> 2) & 0x3333333333333333UL);
    x = (x + (x >> 4)) & 0x0F0F0F0F0F0F0F0FUL;
    x = x * 0x0101010101010101UL;
    return (long)(x >> 56);
}

void popcount(long n, const unsigned long *a, long *counts)
{
    long i;
    for (i = 0; i < n; i++)
        counts[i] = popcount64(a[i]);
}
