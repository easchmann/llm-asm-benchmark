/*
 * jacobi2d -- 5-point Jacobi stencil with two sweeps per time step.
 *
 * Layout: A and B are n x n row-major matrices; A[i][j] == A[i*n + j].
 * Only interior points 1 <= i, j <= n-2 are written; borders stay fixed.
 *
 * One time step:
 *     B[i][j] = 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j])
 *     A[i][j] = 0.2 * (B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j])
 * The first sweep is completed for the whole interior before the second one
 * starts, so the second sweep sees the freshly written B values.
 */

/* One full interior sweep: dst[i][j] = 0.2*(src[i][j] + src[i][j-1] +
 * src[i][j+1] + src[i+1][j] + src[i-1][j]) for 1 <= i,j <= n-2.
 * dst and src must not overlap. */
static inline void jacobi_sweep(double * restrict dst,
                                const double * restrict src,
                                long n)
{
    const long last = n - 1;          /* first index that is not written */
    double * restrict drow = dst + n;
    const double * restrict srow = src + n;

    for (long i = 1; i < last; ++i) {
        const double * restrict up  = srow - n;   /* row i-1 */
        const double * restrict mid = srow;       /* row i   */
        const double * restrict lo  = srow + n;   /* row i+1 */
        double * restrict out = drow;

        for (long j = 1; j < last; ++j) {
            /* evaluation order kept exactly as in the specification */
            out[j] = 0.2 * (mid[j] + mid[j - 1] + mid[j + 1] + lo[j] + up[j]);
        }

        srow += n;
        drow += n;
    }
}

void jacobi2d(long tsteps, long n, double *A, double *B)
{
    double * restrict a = A;
    double * restrict b = B;

    for (long t = 0; t < tsteps; ++t) {
        jacobi_sweep(b, a, n);   /* B <- stencil(A) */
        jacobi_sweep(a, b, n);   /* A <- stencil(B) */
    }
}
