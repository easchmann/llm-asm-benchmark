void popcount(long n, const unsigned long *a, long *counts) {
    for (long i = 0; i < n; ++i) {
        unsigned long x = a[i];
        x = x - ((x >> 1) & 0x5555555555555555ULL);
        x = (x & 0x3333333333333333ULL) + ((x >> 2) & 0x3333333333333333ULL);
        x = (x + (x >> 4)) & 0x0F0F0F0F0F0F0F0FULL;
        x = x * 0x0101010101010101ULL;
        counts[i] = (long)(x >> 56);
    }
}
