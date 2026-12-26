static void heat3d_step(long n, const double *restrict src,
                        double *restrict dst)
{
    const long plane = n * n;
    const long end = n - 1;

    for (long i = 1; i < end; ++i) {
        const long i_offset = i * plane;

        for (long j = 1; j < end; ++j) {
            long p = i_offset + j * n + 1;

            for (long k = 1; k < end; ++k, ++p) {
                const double center = src[p];

                dst[p] =
                    0.125 * (src[p + plane] - 2.0 * center
                             + src[p - plane])
                    + 0.125 * (src[p + n] - 2.0 * center + src[p - n])
                    + 0.125 * (src[p + 1] - 2.0 * center + src[p - 1])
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
