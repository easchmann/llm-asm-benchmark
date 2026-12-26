static void heat3d_step(long n, const double *restrict src,
                        double *restrict dst)
{
    const long last = n - 1;
    const long plane = n * n;

    for (long i = 1; i < last; ++i) {
        for (long j = 1; j < last; ++j) {
            long idx = (i * n + j) * n + 1;

            for (long k = 1; k < last; ++k, ++idx) {
                const double center = src[idx];

                dst[idx] =
                    0.125 * (src[idx + plane] - 2.0 * center
                             + src[idx - plane])
                    + 0.125 * (src[idx + n] - 2.0 * center
                               + src[idx - n])
                    + 0.125 * (src[idx + 1] - 2.0 * center
                               + src[idx - 1])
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
