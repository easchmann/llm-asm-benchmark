double dot(long n, const double *x, const double *y)
{
    double s0 = 0.0, s1 = 0.0, s2 = 0.0, s3 = 0.0;
    long i = 0;

    /* Process four elements per iteration with independent
       accumulators to expose instruction-level parallelism. */
    for (; i + 4 <= n; i += 4) {
        s0 += x[i]     * y[i];
        s1 += x[i + 1] * y[i + 1];
        s2 += x[i + 2] * y[i + 2];
        s3 += x[i + 3] * y[i + 3];
    }

    /* Handle the remaining elements (n is not necessarily a
       multiple of 4). */
    for (; i < n; i++)
        s0 += x[i] * y[i];

    return (s0 + s1) + (s2 + s3);
}
