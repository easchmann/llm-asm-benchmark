static inline void heat3d_step(long n, long plane,
                               const double *restrict src,
                               double *restrict dst)
{
    for (long i = 1; i < n - 1; ++i) {
        for (long j = 1; j < n - 1; ++j) {
            const long base = (i * n + j) * n;
            const double *s = src + base;
            double *d = dst + base;

            for (long k = 1; k < n - 1; ++k) {
                const double center = s[k];
                const double twice_center = 2.0 * center;

                d[k] = 0.125 * (s[k + plane] - twice_center
                                + s[k - plane])
                     + 0.125 * (s[k + n] - twice_center + s[k - n])
                     + 0.125 * (s[k + 1] - twice_center + s[k - 1])
                     + center;
            }
        }
    }
}

void heat3d(long tsteps, long n, double *A, double *B)
{
    const long plane = n * n;

    for (long t = 0; t < tsteps; ++t) {
        heat3d_step(n, plane, A, B);
        heat3d_step(n, plane, B, A);
    }
}
