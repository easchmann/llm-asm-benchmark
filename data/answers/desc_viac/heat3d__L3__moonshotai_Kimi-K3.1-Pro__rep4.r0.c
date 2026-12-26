static void heat3d_step(long n, const double * restrict src,
                        double * restrict dst)
{
    const long nn = n * n;

    for (long i = 1; i < n - 1; ++i) {
        for (long j = 1; j < n - 1; ++j) {
            const long row = (i * n + j) * n;

            for (long k = 1; k < n - 1; ++k) {
                const long p = row + k;
                const double center = src[p];

                dst[p] =
                    0.125 * (src[p + nn] - 2.0 * center + src[p - nn])
                  + 0.125 * (src[p + n]  - 2.0 * center + src[p - n])
                  + 0.125 * (src[p + 1]  - 2.0 * center + src[p - 1])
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
