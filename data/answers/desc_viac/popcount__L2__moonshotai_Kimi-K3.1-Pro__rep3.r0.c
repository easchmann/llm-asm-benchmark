void popcount(long n, const unsigned long *a, long *counts)
{
    for (long i = 0; i < n; ++i) {
        unsigned long x = a[i];
        long count = 0;

        while (x != 0) {
            x &= x - 1;
            ++count;
        }

        counts[i] = count;
    }
}
