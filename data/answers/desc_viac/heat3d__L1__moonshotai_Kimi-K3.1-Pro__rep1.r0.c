static void heat3d_step(long n, long plane_size,
                        const double *restrict src,
                        double *restrict dst)
{
    const long last = n - 1;

    for (long i = 1; i < last; ++i) {
        const long i_offset = i * plane_size;

        for (long j = 1; j < last; ++j) {
            long p = i_offset + j * n + 1;

            for (long k = 1; k < last; ++k, ++p) {
                const double center = src[p];
                const double twice_center = 2.0 * center;

                dst[p] = center
                    + 0.125 * (src[p + plane_size] - twice_center
                               + src[p - plane_size])
                    + 0.125 * (src[p + n] - twice_center
                               + src[p - n])
                    + 0.125 * (src[p + 1] - twice_center
                               + src[p - 1]);
            }
        }
    }
}

void heat3d(long tsteps, long n, double *A, double *B)
{
    const long plane_size = n * n;

    for (long t = 0; t < tsteps; ++t) {
        heat3d_step(n, plane_size, A, B);
        heat3d_step(n, plane_size, B, A);
    }
}
