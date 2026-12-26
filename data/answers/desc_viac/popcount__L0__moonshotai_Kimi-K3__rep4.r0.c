void popcount(long n, const unsigned long *a, long *counts)
{
    const unsigned long m1  = 0x5555555555555555UL;
    const unsigned long m2  = 0x3333333333333333UL;
    const unsigned long m4  = 0x0F0F0F0F0F0F0F0FUL;
    const unsigned long h01 = 0x0101010101010101UL;

    for (long i = 0; i < n; i++) {
        unsigned long x = a[i];

        x -= (x >> 1) & m1;                 /* 2-bit sums */
        x = (x & m2) + ((x >> 2) & m2);     /* 4-bit sums */
        x = (x + (x >> 4)) & m4;            /* 8-bit sums */
        x = (x * h01) >> 56;                /* total count in top byte */

        counts[i] = (long)x;
    }
}
