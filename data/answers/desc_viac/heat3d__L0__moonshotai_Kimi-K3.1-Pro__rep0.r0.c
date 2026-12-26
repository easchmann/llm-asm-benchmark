static void heat3d_step(long n, const double *restrict src,
                        double *restrict dst)
{
    const long plane = n * n;

    for (long i = 1; i < n - 1; ++i) {
        for (long j = 1; j < n - 1; ++j) {
            const long base = (i * n + j) * n;
            const double *s = src + base;
            double *d = dst + base;

            for (long k = 1; k < n - 1; ++k) {
                const double center = s[k];

                d[k] = 0.125 * (s[k + plane] - 2.0 * center
                                + s[k - plane])
                     + 0.125 * (s[k + n] - 2.0 * center + s[k - n])
                     + 0.125 * (s[k + 1] - 2.0 * center + s[k - 1])
                     + center;
            }
        }
    }
}

void heat3d(long tsteps, long n, double *A, double *B)
{
    for (long t = 0; t < tsteps; ++t) {
        heat3d_step(n, A, B);
        heat3d_step(n, B, A);
    }
}
