void popcount(long n, const unsigned long *a, long *counts)
{
    for (long i = 0; i < n; ++i) {
        unsigned long x = a[i];

        /* Parallel summation (SWAR algorithm) for 64-bit popcount */
        x = x - ((x >> 1) & 0x5555555555555555UL);
        x = (x & 0x3333333333333333UL) + ((x >> 2) & 0x3333333333333333UL);
        x = (x + (x >> 4)) & 0x0f0f0f0f0f0f0f0fUL;
        x = x * 0x0101010101010101UL;

        counts[i] = (long)(x >> 56);
    }
}
