/* gemver:
 *   A   <- A + u1*v1^T + u2*v2^T
 *   x   <- x + beta * A^T * y + z      (using the updated A)
 *   w   <- w + alpha * A * x           (using the updated A and x)
 */

void gemver(long n, double alpha, double beta,
            double *A,
            const double *u1, const double *v1,
            const double *u2, const double *v2,
            double *w, double *x,
            const double *y, const double *z)
{
    long i, j;

    /* ---- 1. rank-2 update of A --------------------------------------- */
    for (i = 0; i < n; ++i) {
        double *Ai = A + i * n;
        const double a1 = u1[i];
        const double a2 = u2[i];
        for (j = 0; j < n; ++j)
            Ai[j] += a1 * v1[j] + a2 * v2[j];
    }

    /* ---- 2. x <- x + beta * A^T * y + z ------------------------------- *
     * The dot product  sum_i A[i][j]*y[i]  is accumulated in i order.
     * Columns are handled in blocks so that the accesses to A are
     * cache-friendly while keeping exactly the same summation order.     */
    {
        enum { GEMVER_BLOCK = 256 };
        double buf[GEMVER_BLOCK];

        for (long jb = 0; jb < n; jb += GEMVER_BLOCK) {
            long jbmax = n - jb;
            if (jbmax > GEMVER_BLOCK)
                jbmax = GEMVER_BLOCK;

            for (j = 0; j < jbmax; ++j)
                buf[j] = 0.0;

            for (i = 0; i < n; ++i) {
                const double yi = y[i];
                const double *Ai = A + i * n + jb;
                for (j = 0; j < jbmax; ++j)
                    buf[j] += Ai[j] * yi;
            }

            for (j = 0; j < jbmax; ++j) {
                const long jj = jb + j;
                x[jj] += beta * buf[j] + z[jj];
            }
        }
    }

    /* ---- 3. w <- w + alpha * A * x ----------------------------------- *
     * x here is the already updated x.                                   */
    for (i = 0; i < n; ++i) {
        const double *Ai = A + i * n;
        double s = 0.0;
        for (j = 0; j < n; ++j)
            s += Ai[j] * x[j];
        w[i] += alpha * s;
    }
}
