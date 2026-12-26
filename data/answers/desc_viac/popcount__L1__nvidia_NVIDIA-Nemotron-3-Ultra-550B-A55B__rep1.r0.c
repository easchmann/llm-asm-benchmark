void popcount(long n, const unsigned long *a, long *counts)
{
    for (long i = 0; i < n; ++i) {
        unsigned long x = a[i];

        /* Parallel bit count (SWAR algorithm) for 64-bit words */
        x -= (x >> 1) & 0x5555555555555555UL;
        x = (x & 0x3333333333333333UL) + ((x >> 2) & 0x3333333333333333UL);
        x = (x + (x >> 4)) & 0x0F0F0F0F0F0F0F0FUL;
        x *= 0x0101010101010101UL;
        counts[i] = (long)(x >> 56);
    }
}
