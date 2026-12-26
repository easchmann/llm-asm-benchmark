/* heat3d — explicit 3-D heat-equation stencil.
 *
 * Grid description: n x n x n doubles, index (i,j,k) lives at
 *                  (i*n + j)*n + k      (last index fastest).
 *
 * One timestep = two half steps:
 *      B = A + 0.125 * (D_i A + D_j A + D_k A)   on the interior
 *      A = B + 0.125 * (D_i B + D_j B + D_k B)   on the interior
 * where, e.g., D_i A = A[i+1][j][k] - 2*A[i][j][k] + A[i-1][j][k].
 * Boundary elements of A and B are never modified.
 */

static void heat_half_step(const double *restrict src,
                           double *restrict dst,
                           long n)
{
    const long n2 = n * n;      /* offset between consecutive i-planes */
    long i, j, k;

    /* Plane i = 1 in src / dst (incremental pointers for i). */
    const double *pl = src + n2;
    double *qd = dst + n2;

    for (i = 1; i < n - 1; ++i) {
        /* Row j = 1 inside the current plane. */
        const double *r = pl + n;
        double *o = qd + n;

        for (j = 1; j < n - 1; ++j) {
            const double *rm = r - n;    /* (i  , j-1, *) */
            const double *rp = r + n;    /* (i  , j+1, *) */
            const double *im = r - n2;   /* (i-1, j  , *) */
            const double *ip = r + n2;   /* (i+1, j  , *) */

            for (k = 1; k < n - 1; ++k) {
                const double c = r[k];
                const double di = ip[k] - 2.0 * c + im[k];
                const double dj = rp[k] - 2.0 * c + rm[k];
                const double dk = r[k + 1] - 2.0 * c + r[k - 1];
                o[k] = c + 0.125 * (di + dj + dk);
            }

            r += n;
            o += n;
        }

        pl += n2;
        qd += n2;
    }
}

void heat3d(long tsteps, long n, double *A, double *B)
{
    long t;

    for (t = 0; t < tsteps; ++t) {
        heat_half_step(A, B, n);   /* B <- f(A) */
        heat_half_step(B, A, n);   /* A <- f(B) */
    }
}
