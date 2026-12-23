/*
 * gemver (BLAS-2 style kernel)
 *
 *   A += u1*v1' + u2*v2'
 *   x += beta*A'*y + z
 *   w += alpha*A*x
 *
 * All orderings of the floating point operations respect the reference
 * program: every w[i] is accumulated over j = 0 .. n-1 in that order and
 * every x[i] is accumulated over j = 0 .. n-1 in that order.
 */

void gemver(long n, double alpha, double beta,
            double *A, const double *u1, const double *v1,
            const double *u2, const double *v2,
            double *w, double *x, const double *y, const double *z)
{
    double       * restrict A_  = A;
    const double * restrict U1  = u1;
    const double * restrict V1  = v1;
    const double * restrict U2  = u2;
    const double * restrict V2  = v2;
    double       * restrict W   = w;
    double       * restrict X   = x;
    const double * restrict Y   = y;
    const double * restrict Z   = z;

    const unsigned long N = (unsigned long)n;
    unsigned long row;
    long i, j;

    /* ------------------------------------------------------------------
     * 1)  A[i][j] = A[i][j] + u1[i]*v1[j] + u2[i]*v2[j]
     * 2)  x[i]     = x[i]      + beta*A[j][i]*y[j]
     *
     * Both are traversed in row-major order (here: outer loop is the row
     * index of A, inner loop the column index), so every array is touched
     * completely sequentially.  The row index runs monotonically upwards,
     * therefore each x[i] receives its contributions in exactly the same
     * order as in the original nested loops.
     *
     * In addition to merging the two passes the updated value of A[i][j]
     * is reused immediately for the x update, which removes one full pass
     * over the very large A array.
     * ------------------------------------------------------------------ */
    row = 0;
    for (j = 0; j < n; ++j) {
        double *Aj = A_ + row;
        const double s1 = U1[j];
        const double s2 = U2[j];
        const double yj = Y[j];

        for (i = 0; i < n; ++i) {
            const double aij = Aj[i] + s1 * V1[i] + s2 * V2[i];
            Aj[i] = aij;
            X[i] = X[i] + beta * aij * yj;
        }
        row += N;
    }

    /* 3)  x[i] = x[i] + z[i] */
    for (i = 0; i < n; ++i) {
        X[i] = X[i] + Z[i];
    }

    /* ------------------------------------------------------------------
     * 4)  w[i] = w[i] + alpha*A[i][j]*x[j]
     *
     * Rows are processed four at a time so that four independent
     * accumulation chains are kept alive; this hides the latency of the
     * adds without changing the per-row summation order.  A is streamed
     * sequentially and x is reused from cache for each group of rows.
     * ------------------------------------------------------------------ */
    row = 0;
    for (i = 0; i + 3 < n; i += 4) {
        const double *a0 = A_ + row;
        const double *a1 = a0 + N;
        const double *a2 = a1 + N;
        const double *a3 = a2 + N;

        double w0 = W[i];
        double w1 = W[i + 1];
        double w2 = W[i + 2];
        double w3 = W[i + 3];

        for (j = 0; j < n; ++j) {
            const double xj = X[j];
            w0 = w0 + alpha * a0[j] * xj;
            w1 = w1 + alpha * a1[j] * xj;
            w2 = w2 + alpha * a2[j] * xj;
            w3 = w3 + alpha * a3[j] * xj;
        }

        W[i]     = w0;
        W[i + 1] = w1;
        W[i + 2] = w2;
        W[i + 3] = w3;

        row += 4 * N;
    }

    /* remaining rows (n not a multiple of 4) */
    for (; i < n; ++i) {
        const double *ai = A_ + row;
        double wi = W[i];

        for (j = 0; j < n; ++j) {
            wi = wi + alpha * ai[j] * X[j];
        }
        W[i] = wi;
        row += N;
    }
}
