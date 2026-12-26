static void heat3d_pass(long n, const double *restrict src,
                        double *restrict dst)
{
    const long plane = n * n;

    for (long i = 1; i < n - 1; ++i) {
        for (long j = 1; j < n - 1; ++j) {
            long p = (i * n + j) * n + 1;

            for (long k = 1; k < n - 1; ++k, ++p) {
                const double center = src[p];

                dst[p] =
                    0.125 * (src[p + plane] - 2.0 * center
                             + src[p - plane])
                    + 0.125 * (src[p + n] - 2.0 * center
                               + src[p - n])
                    + 0.125 * (src[p + 1] - 2.0 * center
                               + src[p - 1])
                    + center;
            }
        }
    }
}

void heat3d(long tsteps, long n, double *A, double *B)
{
    for (long t = 0; t < tsteps; ++t) {
        heat3d_pass(n, A, B);
        heat3d_pass(n, B, A);
    }
}
