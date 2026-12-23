void prefix_sum(long n, const long *a, long *out)
{
    if (n <= 0) {
        return;
    }

    out[0] = a[0];
    for (long i = 1; i < n; ++i) {
        out[i] = out[i - 1] + a[i];
    }
}
