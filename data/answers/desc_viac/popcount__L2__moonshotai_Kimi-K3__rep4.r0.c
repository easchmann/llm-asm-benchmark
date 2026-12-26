void popcount(long n, const unsigned long *a, long *counts)
{
    long i;

    for (i = 0; i < n; i++) {
        unsigned long x = a[i];

        /* SWAR popcount for 64-bit words */
        x = x - ((x >> 1) & 0x5555555555555555UL);
        x = (x & 0x3333333333333333UL) + ((x >> 2) & 0x3333333333333333UL);
        x = (x + (x >> 4)) & 0x0F0F0F0F0F0F0F0FUL;
        x = (x * 0x0101010101010101UL) >> 56;

        counts[i] = (long)x;
    }
}
