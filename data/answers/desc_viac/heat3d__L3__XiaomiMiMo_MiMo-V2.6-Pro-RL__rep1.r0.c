/* heat3d: 3-D discrete heat equation on an n x n x n grid.
 *
 * Element (i, j, k) of an array lives at index (i*n + j)*n + k.
 *
 * One half step maps src -> dst for every interior point:
 *
 *   dst[i][j][k] = src[i][j][k]
 *                + 0.125 * (src[i+1][j][k] - 2*src[i][j][k] + src[i-1][j][k])
 *                + 0.125 * (src[i][j+1][k] - 2*src[i][j][k] + src[i][j-1][k])
 *                + 0.125 * (src[i][j][k+1] - 2*src[i][j][k] + src[i][j][k-1])
 *
 * Boundary elements are never written, hence they keep their initial values.
 *
 * A and B are used alternately as source and destination, so both carry the
 * updated interior values when the function returns.
 */

static void heat3d_sweep(long n, long nn,
                         const double *restrict src,
                         double *restrict dst)
{
    long i, j, k;

    for (i = 1; i < n - 1; ++i) {
        /* the three planes involved in the i-direction difference */
        const double *plane_ip = src + (i + 1) * nn;
        const double *plane_i0 = src + i * nn;
        const double *plane_im = src + (i - 1) * nn;
        double *plane_out = dst + i * nn;

        for (j = 1; j < n - 1; ++j) {
            const double *row_ip = plane_ip + j * n;
            const double *row_i0 = plane_i0 + j * n;
            const double *row_im = plane_im + j * n;
            const double *row_jp = plane_i0 + (j + 1) * n;
            const double *row_jm = plane_i0 + (j - 1) * n;
            double *row_out = plane_out + j * n;

            for (k = 1; k < n - 1; ++k) {
                double c = row_i0[k];

                row_out[k] = c
                    + 0.125 * (row_ip[k] - 2.0 * c + row_im[k])
                    + 0.125 * (row_jp[k] - 2.0 * c + row_jm[k])
                    + 0.125 * (row_i0[k + 1] - 2.0 * c + row_i0[k - 1]);
            }
        }
    }
}

void heat3d(long tsteps, long n, double *A, double *B)
{
    const long plane = n * n;   /* distance between successive i-planes */
    long t;

    for (t = 0; t < tsteps; ++t) {
        heat3d_sweep(n, plane, A, B);   /* A -> B */
        heat3d_sweep(n, plane, B, A);   /* B -> A */
    }
}
