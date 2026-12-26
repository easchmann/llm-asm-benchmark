static void heat3d_step(long n, const double *restrict src,
                        double *restrict dst)
{
    const long plane = n * n;

    for (long i = 1; i <= n - 2; ++i) {
        for (long j = 1; j <= n - 2; ++j) {
            const long plane_base = (i * n + j) * n;

            for (long k = 1; k <= n - 2; ++k) {
                const long p = plane_base + k;
                const double c = src[p];

                dst[p] =
                    0.125 * (src[p + plane] - 2.0 * c + src[p - plane])
                    + 0.125 * (src[p + n] - 2.0 * c + src[p - n])
                    + 0.125 * (src[p + 1] - 2.0 * c + src[p - 1])
                    + c;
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
