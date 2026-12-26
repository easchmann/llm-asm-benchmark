void prefix_sum(long n, const long *a, long *out) {
    long sum = a[0];
    out[0] = sum;
    for (long i = 1; i < n; ++i) {
        sum += a[i];
        out[i] = sum;
    }
}
