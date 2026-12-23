static void heat3d_update(long n, double *restrict dst,
                          const double *restrict src)
{
    const long plane = n * n;

    for (long i = 1; i < n - 1; ++i) {
        for (long j = 1; j < n - 1; ++j) {
            const long row = (i * n + j) * n;
            const double *s = src + row;
            double *d = dst + row;

            for (long k = 1; k < n - 1; ++k) {
                const double center = s[k];

                d[k] = center
                     + 0.125 * (s[k + plane] - 2.0 * center
                                + s[k - plane])
                     + 0.125 * (s[k + n] - 2.0 * center
                                + s[k - n])
                     + 0.125 * (s[k + 1] - 2.0 * center
                                + s[k - 1]);
            }
        }
    }
}

void heat3d(long tsteps, long n, double *A, double *B)
{
    for (long t = 0; t < tsteps; ++t) {
        heat3d_update(n, B, A);
        heat3d_update(n, A, B);
    }
}
