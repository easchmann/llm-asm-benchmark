static void heat3d_sweep(long n, const double *restrict src,
                         double *restrict dst)
{
    const long last = n - 1;
    const long plane = n * n;

    for (long i = 1; i < last; ++i) {
        const long io = i * plane;

        for (long j = 1; j < last; ++j) {
            const long base = io + j * n;
            const double *s = src + base;
            double *d = dst + base;

            for (long k = 1; k < last; ++k) {
                const double center = s[k];
                const double di = s[k + plane] - 2.0 * center
                                + s[k - plane];
                const double dj = s[k + n] - 2.0 * center
                                + s[k - n];
                const double dk = s[k + 1] - 2.0 * center
                                + s[k - 1];

                d[k] = center + 0.125 * (di + dj + dk);
            }
        }
    }
}

void heat3d(long tsteps, long n, double *A, double *B)
{
    for (long t = 0; t < tsteps; ++t) {
        heat3d_sweep(n, A, B);
        heat3d_sweep(n, B, A);
    }
}
