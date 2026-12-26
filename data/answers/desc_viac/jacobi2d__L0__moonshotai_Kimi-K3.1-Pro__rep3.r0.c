static inline void jacobi2d_stencil_row(long n,
                                        const double *restrict src,
                                        double *restrict dst,
                                        long i)
{
    const double *center = src + i * n;
    const double *north = center - n;
    const double *south = center + n;
    double *out = dst + i * n;

    for (long j = 1; j < n - 1; ++j) {
        out[j] = 0.2 * (center[j] + center[j - 1] + center[j + 1]
                        + south[j] + north[j]);
    }
}

void jacobi2d(long tsteps, long n, double *A, double *B)
{
    const long last = n - 2;

    for (long t = 0; t < tsteps; ++t) {
        /*
         * Fuse the two sweeps by rows.  After B row i has been computed,
         * A row i-1 can be updated: all three B rows it needs are ready,
         * and subsequent B rows no longer read that A row.
         */
        jacobi2d_stencil_row(n, A, B, 1);

        for (long i = 2; i <= last; ++i) {
            jacobi2d_stencil_row(n, A, B, i);
            jacobi2d_stencil_row(n, B, A, i - 1);
        }

        jacobi2d_stencil_row(n, B, A, last);
    }
}
