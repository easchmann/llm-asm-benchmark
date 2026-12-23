/* heat3d.c
 * ---------------------------------------------------------------------------
 * Explicit 3-D heat equation stencil with double buffering.
 *
 * Layout  : an n x n x n array is stored flat with the k index varying
 *           fastest; element (i,j,k) is at (i*n + j)*n + k.
 *
 * One time step = two half steps:
 *
 *     B = A + 0.125 * ( D_i(A) + D_j(A) + D_k(A) )
 *     A = B + 0.125 * ( D_i(B) + D_j(B) + D_k(B) )
 *
 * with  D_i(A) = A[i+1][j][k] - 2*A[i][j][k] + A[i-1][j][k], etc.
 *
 * Only interior points 1 <= i,j,k <= n-2 are written; the boundaries of both
 * arrays are read (as neighbours of interior points) but never modified.
 * A and B do not overlap.
 * ---------------------------------------------------------------------------
 */

static void heat3d_half_step(double * restrict dst,
                             const double * restrict src,
                             long n)
{
    const long nn   = n * n;        /* stride between two adjacent i-planes */
    const long nint = n - 2;        /* interior points along one axis       */

    for (long i = 1; i <= nint; ++i) {
        const double *sp = src + i * nn;        /* plane i of src */
        double       *dp = dst + i * nn;        /* plane i of dst */

        for (long j = 1; j <= nint; ++j) {
            /* first interior element (k = 1) of row j in plane i */
            const double *cs = sp + j * n + 1;
            double       *cd = dp + j * n + 1;

            for (long k = 1; k <= nint; ++k) {
                const double c  = cs[0];

                /* D_i : planes i+1 / i-1 */
                const double di = cs[nn] - 2.0 * c + cs[-nn];
                /* D_j : rows  j+1 / j-1  */
                const double dj = cs[n]  - 2.0 * c + cs[-n];
                /* D_k : columns k+1 / k-1 */
                const double dk = cs[1]  - 2.0 * c + cs[-1];

                cd[0] = c + 0.125 * (di + dj + dk);

                ++cs;
                ++cd;
            }
        }
    }
}

void heat3d(long tsteps, long n, double *A, double *B)
{
    for (long t = 0; t < tsteps; ++t) {
        heat3d_half_step(B, A, n);      /* A -> B */
        heat3d_half_step(A, B, n);      /* B -> A */
    }
}
