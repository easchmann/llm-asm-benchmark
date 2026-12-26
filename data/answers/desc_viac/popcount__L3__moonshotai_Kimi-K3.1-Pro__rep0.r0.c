void popcount(long n, const unsigned long *a, long *counts)
{
    for (long i = 0; i < n; ++i) {
        unsigned long x = a[i];
        long count = 0;

        while (x != 0UL) {
            x &= x - 1UL;
            ++count;
        }

        counts[i] = count;
    }
}
