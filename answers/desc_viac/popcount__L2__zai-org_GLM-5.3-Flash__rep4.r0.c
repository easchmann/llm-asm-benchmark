void popcount(long n, const unsigned long *a, long *counts)
{
    for (long i = 0; i < n; i++) {
        unsigned long x = a[i];

        /* SWAR popcount: counts bits in each 2-bit field, then widens */
        x = x - ((x >> 1) & 0x5555555555555555UL);
        x = (x & 0x3333333333333333UL) + ((x >> 2) & 0x3333333333333333UL);
        x = (x + (x >> 4)) & 0x0f0f0f0f0f0f0f0fUL;

        /* Sum the 8 byte-counts (each at most 8) */
        x = x + (x >> 8);
        x = x + (x >> 16);
        x = x + (x >> 32);

        counts[i] = (long)(x & 0x7fUL);
    }
}
