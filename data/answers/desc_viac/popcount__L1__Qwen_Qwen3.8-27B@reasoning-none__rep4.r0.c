void popcount(long n, const unsigned long *a, long *counts)
{
    for (long i = 0; i < n; i++) {
        unsigned long v = a[i];
        long c = 0;
        while (v) {
            c += v & 1UL;
            v >>= 1;
        }
        counts[i] = c;
    }
}
