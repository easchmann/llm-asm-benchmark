static inline void heat3d_step(long n,
                               const double *restrict src,
                               double *restrict dst)
{
    const long plane = n * n;
    const long last = n - 1;

    for (long i = 1; i < last; ++i) {
        const long ic = i * plane;
        const long ip = ic + plane;
        const long im = ic - plane;

        for (long j = 1; j < last; ++j) {
            const long row = ic + j * n;

            const double *center = src + row;
            const double *north = src + (ip + j * n);
            const double *south = src + (im + j * n);
            const double *east = center + n;
            const double *west = center - n;
            double *out = dst + row;

            for (long k = 1; k < last; ++k) {
                const double c = center[k];

                out[k] = c
                    + 0.125 * (north[k] - 2.0 * c + south[k])
                    + 0.125 * (east[k] - 2.0 * c + west[k])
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
