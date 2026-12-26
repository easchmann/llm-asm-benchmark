/*
 * heat3d - three-dimensional heat-equation (Jacobi) update.
 *
 * A and B are n x n n arrays stored with the last index fastest:
 * element (i, j, k) lives at (i*n + j)*n + k.
 *
 * Every time step consists of two half-steps:
 *
 *   B[i][j][k] <- A[i][j][k]
 *                 + 0.125*(A[i+1][j][k] - 2*A[i][j][k] + A[i-1][j][k])
 *                 + 0.125*(A[i][j+1][k] - 2*A[i][j][k] + A[i][j-1][k])
 *                 + 0.125*(A[i][j][k+1] - 2*A[i][j][k] + A[i][j][k-1])
 *
 *   A[i][j][k] <- the same expression with A and B exchanged.
 *
 * Only the interior points 1 <= i,j,k <= n-2 are written; the boundary
 * values of both arrays remain untouched and are only read.
 *
 * Inner-most loop runs over k, i.e. over the fastest-varying contiguous
 * index, so all accesses are unit-stride; the six neighbour values come
 * from three source rows and from the two neighbouring elements of the
 * current row.
 */

static inline void heat3d_half(long n,
                               double * restrict out,
                               const double * restrict src)
{
    const long stop = n - 1;      /* first index that is not interior */
    const long n2   = n * n;      /* offset between two i-planes      */

    long i, j, k;

    for (i = 1; i < stop; ++i) {
        /* source rows of planes i-1, i, i+1 and destination plane i */
        const double *sm = src + (i - 1) * n2;
        const double *s0 = src +  i      * n2;
        const double *sp = src + (i + 1) * n2;
        double       *o0 = out +  i      * n2;

        for (j = 1; j < stop; ++j) {
            const double *rm = sm + j * n;        /* (i-1, j  ) */
            const double *r0 = s0 + j * n;        /* (i  , j  ) */
            const double *rp = sp + j * n;        /* (i+1, j  ) */
            const double *ru = s0 + (j - 1) * n;  /* (i  , j-1) */
            const double *rd = s0 + (j + 1) * n;  /* (i  , j+1) */
            double       *ro = o0 + j * n;        /* output row */

            for (k = 1; k < stop; ++k) {
                const double c = r0[k];

                ro[k] = c
                      + 0.125 * (rp[k] - 2.0 * c + rm[k])
                      + 0.125 * (rd[k] - 2.0 * c + ru[k])
                      + 0.125 * (r0[k + 1] - 2.0 * c + r0[k - 1]);
            }
        }
    }
}

void heat3d(long tsteps, long n, double *A, double *B)
{
    /* A and B do not overlap (given), so restrict lets the compiler
     * generate fully vectorised code without aliasing runtime checks. */
    double * restrict a = A;
    double * restrict b = B;
    long t;

    for (t = 0; t < tsteps; ++t) {
        heat3d_half(n, b, a);   /* B <- stencil read from A */
        heat3d_half(n, a, b);   /* A <- stencil read from B */
    }
}
