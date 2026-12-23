static inline void heat3d_step(long n,
                               const double *restrict src,
                               double *restrict dst)
{
    const long plane = n * n;
    const long interior = n - 2;

    for (long i = 1; i < n - 1; ++i) {
        for (long j = 1; j < n - 1; ++j) {
            const long offset = (i * n + j) * n + 1;
            const double *s = src + offset;
            double *d = dst + offset;

            for (long k = 0; k < interior; ++k) {
                const double c = s[k];

                d[k] = c
                    + 0.125 * (s[k + plane] - 2.0 * c + s[k - plane])
                    + 0.125 * (s[k + n]     - 2.0 * c + s[k - n])
                    + 0.125 * (s[k + 1]     - 2.0 * c + s[k - 1]);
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
