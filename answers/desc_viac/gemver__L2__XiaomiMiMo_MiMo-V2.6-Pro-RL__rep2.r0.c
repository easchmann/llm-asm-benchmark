/* gemver -------------------------------------------------------------------------
 *
 *   A  <-  A + u1 * v1^T + u2 * v2^T
 *   x  <-  x + beta * A^T * y + z
 *   w  <-  w + alpha * A * x
 *
 * A is an n x n matrix stored row-major: element (i, j) is A[i*n + j].
 * The steps are chained (step 2 uses the updated A, step 3 the updated x).
 *
 * Implementation notes:
 *  - Steps 1 and 2 are fused: every updated element of A is used immediately
 *    for the product A^T*y, so the two loops can be merged without changing
 *    the order in which the contributions are added to x (they are still
 *    accumulated in increasing i, exactly as in the unfused formulation).
 *  - The fused loop is blocked over the columns of A, so the piece of x that
 *    is touched in a block stays in L1 while the rows of A are streamed.
 *    Without blocking, all of x would be read/written once per row of A.
 *  - Step 3 is a plain matrix-vector product with the natural row-major
 *    traversal of A; w[i] is accumulated in a register.
 *  - The local 'restrict' aliases are simply the parameter arrays; the caller
 *    guarantees that no two of the arrays overlap.
 */

void gemver(long n, double alpha, double beta,
            double *A, const double *u1, const double *v1,
            const double *u2, const double *v2,
            double *w, double *x,
            const double *y, const double *z)
{
    enum { BLK = 64 };              /* elements per column block */

    double * restrict Ar = A;
    double * restrict wr = w;
    double * restrict xr = x;
    const double * restrict u1r = u1;
    const double * restrict v1r = v1;
    const double * restrict u2r = u2;
    const double * restrict v2r = v2;
    const double * restrict yr  = y;
    const double * restrict zr  = z;

    long i, j, jj, jmax;

    /* ---- A = A + u1*v1^T + u2*v2^T  ;  x = x + beta*A^T*y  (fused) ---- */
    for (jj = 0; jj < n; jj += BLK) {
        jmax = jj + BLK;
        if (jmax > n) jmax = n;

        for (i = 0; i < n; ++i) {
            const double a1 = u1r[i];
            const double a2 = u2r[i];
            const double yi = yr[i];
            double *Ai = Ar + i * n;

            for (j = jj; j < jmax; ++j) {
                const double t = Ai[j] + a1 * v1r[j] + a2 * v2r[j];
                Ai[j] = t;
                xr[j] = xr[j] + (beta * t) * yi;   /* uses updated A[i][j] */
            }
        }
    }

    /* ---- x = x + z ---- */
    for (i = 0; i < n; ++i)
        xr[i] = xr[i] + zr[i];

    /* ---- w = w + alpha*A*x ---- */
    for (i = 0; i < n; ++i) {
        const double *Ai = Ar + i * n;
        double wi = wr[i];

        for (j = 0; j < n; ++j) {
            const double xj = xr[j];
            wi = wi + (alpha * Ai[j]) * xj;
        }

        wr[i] = wi;
    }
}
