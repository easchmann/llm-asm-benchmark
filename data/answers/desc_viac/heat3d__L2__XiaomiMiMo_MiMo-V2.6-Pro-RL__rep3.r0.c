/*
 * heat3d - explicit 3-D heat equation stencil.
 *
 * Memory layout: A and B are n x n x n arrays, row-major with the last
 * index fastest: element (i, j, k) is at index (i*n + j)*n + k.
 *
 * Each timestep consists of two half-updates:
 *     B = A + 0.125 * (D_i A + D_j A + D_k A)   (interior only)
 *     A = B + 0.125 * (D_i B + D_j B + D_k B)   (interior only)
 * where e.g. D_i A = A[i+1][j][k] - 2*A[i][j][k] + A[i-1][j][k].
 *
 * Boundary elements (i, j or k equal to 0 or n-1) are never written, so
 * they act as fixed Dirichlet boundaries for both A and B.
 */

static void heat_half(long n, const double *restrict src,
                      double *restrict dst)
{
    const long nsq = n * n;
    const long nc  = n - 2;

    for (long i = 1; i <= nc; ++i) {
        const double *plane_c  = src + i * nsq;
        const double *plane_im = plane_c - nsq;
        const double *plane_ip = plane_c + nsq;
        double       *plane_o  = dst + i * nsq;

        for (long j = 1; j <= nc; ++j) {
            const double *row_j  = plane_c + j * n;
            const double *row_jp = row_j + n;
            const double *row_jm = row_j - n;
            const double *row_ip = plane_ip + j * n;
            const double *row_im = plane_im + j * n;
            double       *out    = plane_o + j * n;

            for (long k = 1; k <= nc; ++k) {
                const double center = row_j[k];

                const double di = row_ip[k] - 2.0 * center + row_im[k];
                const double dj = row_jp[k] - 2.0 * center + row_jm[k];
                const double dk = row_j[k + 1] - 2.0 * center + row_j[k - 1];

                out[k] = center + 0.125 * ((di + dj) + dk);
            }
        }
    }
}

void heat3d(long tsteps, long n, double *A, double *B)
{
    for (long t = 0; t < tsteps; ++t) {
        heat_half(n, A, B);   /* B <- update of A                       */
        heat_half(n, B, A);   /* A <- update of B (next timestep value) */
    }
}
