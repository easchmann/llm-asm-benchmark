void popcount(long n, const unsigned long *a, long *counts)
{
    for (long i = 0; i < n; ++i) {
        counts[i] = __builtin_popcountll(a[i]);
    }
}
