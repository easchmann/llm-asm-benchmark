static inline void heat3d_step(long n,
                               const double *restrict src,
                               double *restrict dst)
{
    const long plane = n * n;
    const long last = n - 1;

    for (long i = 1; i < last; ++i) {
        for (long j = 1; j < last; ++j) {
            const long base = i * plane + j * n;

            const double *center = src + base;
            const double *prev_i = center - plane;
            const double *next_i = center + plane;
            const double *prev_j = center - n;
            const double *next_j = center + n;
            double *out = dst + base;

            for (long k = 1; k < last; ++k) {
                const double c = center[k];

                out[k] = c
                    + 0.125 * (next_i[k] - 2.0 * c + prev_i[k])
                    + 0.125 * (next_j[k] - 2.0 * c + prev_j[k])
                    + 0.125 * (center[k + 1] - 2.0 * c + center[k - 1]);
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
