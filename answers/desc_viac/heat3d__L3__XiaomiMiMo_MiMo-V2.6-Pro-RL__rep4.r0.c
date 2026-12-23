/* heat3d - 3-D heat equation relaxation on an n x n x x grid.
 *
 * Memory layout: element (i,j,k) lives at (i*n + j)*n + k  (k fastest).
 *
 * Each timestep performs two full sweeps of the 7-point Jacobi stencil:
 *     dst[i,j,k] = src[i,j,k]
 *                + 0.125*(src[i-1,j,k] - 2*src[i,j,k] + src[i+1,j,k])
 *                + 0.125*(src[i,j-1,k] - 2*src[i,j,k] + src[i,j+1,k])
 *                + 0.125*(src[i,j,k-1] - 2*src[i,j,k] + src[i,j,k+1])
 * for every interior point (1 <= i,j,k <= n-2); boundary values are never
 * written, so they stay fixed throughout.
 *
 * The innermost loop runs along k, i.e. along contiguous memory, so all six
 * neighbour streams are strided by 1 and the loop vectorises directly.
 */

static void heat3d_sweep(double *restrict dst,
                         const double *restrict src,
                         long n,
                         long nsq)
{
    const double w = 0.125;
    const long   hm = n - 1;      /* one past the last interior index */
    long i, j, k;

    for (i = 1; i < hm; ++i) {
        const double *s_i   = src + i * nsq;
        const double *s_im1 = s_i - nsq;          /* row i-1, same j */
        const double *s_ip1 = s_i + nsq;          /* row i+1, same j */
        double       *d_i   = dst + i * nsq;

        for (j = 1; j < hm; ++j) {
            const double *s_c  = s_i   + j * n;
            const double *s_jm = s_c   - n;       /* j-1 */
            const double *s_jp = s_c   + n;       /* j+1 */
            const double *s_im = s_im1 + j * n;   /* i-1 */
            const double *s_ip = s_ip1 + j * n;   /* i+1 */
            double       *d_c  = d_i   + j * n;

            for (k = 1; k < hm; ++k) {
                const double c  = s_c[k];
                const double dx = s_im[k]  - 2.0 * c + s_ip[k];
                const double dy = s_jm[k]  - 2.0 * c + s_jp[k];
                const double dz = s_c[k-1] - 2.0 * c + s_c[k+1];

                d_c[k] = c + w * dx + w * dy + w * dz;
            }
        }
    }
}

void heat3d(long tsteps, long n, double *A, double *B)
{
    const long nsq = n * n;
    long t;

    for (t = 0; t < tsteps; ++t) {
        heat3d_sweep(B, A, n, nsq);   /* A -> B */
        heat3d_sweep(A, B, n, nsq);   /* B -> A */
    }
}
