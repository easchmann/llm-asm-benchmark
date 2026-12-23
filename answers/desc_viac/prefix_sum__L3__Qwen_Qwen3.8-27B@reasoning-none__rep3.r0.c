void prefix_sum(long n, const long *a, long *out) {
    if (n <= 0) {
        return;
    }
    long sum = 0;
    for (long i = 0; i < n; i++) {
        sum += a[i];
        out[i] = sum;
    }
}
