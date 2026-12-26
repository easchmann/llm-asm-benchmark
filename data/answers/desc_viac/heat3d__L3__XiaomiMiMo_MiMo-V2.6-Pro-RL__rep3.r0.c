/*
 * heat3d.c
 *
 * Double-buffered 3-D heat diffusion on an n x n n grid.
 *
 * Memory layout: element (i, j, k) of an array X lives at X[(i*n + j)*n + k],
 * i.e. the last index is the fastest-varying one.  Only interior points
 * (1 <= i, j, k <= n-2) are updated; the boundaries of both arrays are left
 * exactly as given.  One "tstep" = one sweep A -> B followed by one sweep
 * B -> A, so after heat3d() returns the current state is in A.
 */

static inline void heat3d_sweep(long n,
                                const double * restrict src,
                                double * restrict dst)
{
    const long row_stride = n;
    const long plane_stride = n * n;
    const long imax = n - 1;
    long i, j, k;

    for (i = 1; i < imax; ++i) {
        const double *plane_c  = src + i * plane_stride;
        const double *plane_im1 = plane_c - plane_stride;
        const double *plane_ip1 = plane_c + plane_stride;
        double *out_plane = dst + i * plane_stride;

        for (j = 1; j < imax; ++j) {
            const double *row_c   = plane_c + j * row_stride;
            const double *row_jm1 = row_c - row_stride;
            const double *row_jp1 = row_c + row_stride;
            const double *row_im1 = plane_im1 + j * row_stride;
            const double *row_ip1 = plane_ip1 + j * row_stride;
            double *out_row = out_plane + j * row_stride;

            for (k = 1; k < imax; ++k) {
                const double c = row_c[k];

                /* second difference along x (i), y (j) and z (k) */
                const double d2i = row_im1[k] - 2.0 * c + row_ip1[k];
                const double d2j = row_jm1[k] - 2.0 * c + row_jp1[k];
                const double d2k = row_c[k - 1] - 2.0 * c + row_c[k + 1];

                out_row[k] = c + 0.125 * (d2i + d2j + d2k);
            }
        }
    }
}

void heat3d(long tsteps, long n, double *A, double *B)
{
    long t;

    for (t = 0; t < tsteps; ++t) {
        heat3d_sweep(n, A, B);   /* A -> B */
        heat3d_sweep(n, B, A);   /* B -> A */
    }
}
