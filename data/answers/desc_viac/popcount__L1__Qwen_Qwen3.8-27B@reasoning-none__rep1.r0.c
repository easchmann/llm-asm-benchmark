void popcount(long n, const unsigned long *a, long *counts)
{
    for (long i = 0; i < n; i++) {
        unsigned long x = a[i];
        long count = 0;
        while (x) {
            count += (x & 1UL);
            x >>= 1;
        }
        counts[i] = count;
    }
}
