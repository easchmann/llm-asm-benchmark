/* ------------------------------------------------------------------ *
 *  gemver  --  the PolyBench "gemver" kernel
 *
 *      A := A + u1 * v1^T + u2 * v2^T      (rank-2 update)
 *      x := x + beta * A^T * y + z
 *      w := w + alpha * A * x
 *
 *  A is n x n in row-major order (element (i,j) is A[i*n + j]),
 *  all vectors have n elements, no two arrays overlap, n >= 1.
 *  A, x and w are read/written; everything else is read only.
 *  The steps are executed strictly in the given order, i.e. each step
 *  consumes the values produced by the preceding steps.
 *
 *  Evaluation order of every expression matches the canonical
 *  reference formulation
 *      A[i][j] = A[i][j] + u1[i]*v1[j] + u2[i]*v2[j]
 *      x[j]    = x[j]    + beta*A[i][j]*y[i]
 *      x[j]    = x[j]    + z[j]
 *      w[i]    = w[i]    + alpha*A[i][j]*x[j]
 *  so results are identical up to (at most) rounding behaviour.
 * ------------------------------------------------------------------ */

void gemver(long n, double alpha, double beta,
            double *A,
            const double *u1, const double *v1,
            const double *u2, const double *v2,
            double *w, double *x,
            const double *y, const double *z)
{
    /* Local aliases are qualified "restrict": the caller guarantees that
       no two arrays overlap, so every inner loop is a set of independent
       streaming accesses and the compiler is free to turn them into plain
       contiguous vector code.  Only these aliases are used from here on. */
    double       * restrict Ap  = A;
    double       * restrict wp  = w;
    double       * restrict xp  = x;
    const double * restrict u1p = u1;
    const double * restrict v1p = v1;
    const double * restrict u2p = u2;
    const double * restrict v2p = v2;
    const double * restrict yp  = y;
    const double * restrict zp  = z;

    const long ld = n;              /* row stride of A */

    /* ----------------------------------------------------------------
     * Step 1:  A := A + u1 v1^T + u2 v2^T
     * Step 2:  x := x + beta A^T y
     *
     * Both are fused into a single pass over the rows of A: row i is
     * updated once and, while it is still in cache, its contribution to
     * every component of x is accumulated.  Arithmetic stays exactly the
     * same as in the two separate loops (a row update is finished before
     * that row is used for the x update).
     * ---------------------------------------------------------------- */
    for (long i = 0; i < n; ++i) {
        double * const Ai = Ap + i * ld;
        const double a1 = u1p[i];
        const double a2 = u2p[i];
        const double yi = yp[i];

        for (long j = 0; j < n; ++j) {
            /* new A[i][j] = ((A[i][j] + u1[i]*v1[j]) + u2[i]*v2[j]) */
            const double at = Ai[j] + a1 * v1p[j] + a2 * v2p[j];
            Ai[j] = at;

            /* x[j] += beta * A[i][j] * y[i]  with the updated A[i][j] */
            xp[j] += beta * at * yi;
        }
    }

    /* ----------------------------------------------------------------
     * Step 2 (continued):  x := x + z
     * ---------------------------------------------------------------- */
    for (long j = 0; j < n; ++j) {
        xp[j] += zp[j];
    }

    /* ----------------------------------------------------------------
     * Step 3:  w := w + alpha A x  (uses the final A and x)
     * ---------------------------------------------------------------- */
    for (long i = 0; i < n; ++i) {
        const double * const Ai = Ap + i * ld;
        double wi = wp[i];

        for (long j = 0; j < n; ++j) {
            wi += alpha * Ai[j] * xp[j];
        }

        wp[i] = wi;
    }
}
