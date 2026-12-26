/*
 * gemver
 *
 *   A[i][j] <- A[i][j] + u1[i]*v1[j] + u2[i]*v2[j]
 *   x[i]    <- x[i] + beta * sum_j A[j][i]*y[j] + z[i]
 *   w[i]    <- w[i] + alpha * sum_j A[i][j]*x[j]
 *
 * Row-major storage, n x n matrix in A, vectors of length n.
 * All arithmetic is done in exactly the order written above.
 */

void gemver(long n, double alpha, double beta,
            double *A, const double *u1, const double *v1,
            const double *u2, const double *v2,
            double *w, double *x, const double *y, const double *z)
{
    long i, j, k;

    if (n <= 0)
        return;

    /* ------------------------------------------------------------------
     * 1) A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
     *
     * Row-wise traversal: every stream (A row, v1, v2) is sequential.
     * The expression below is exactly A + (u1*v1) + (u2*v2), evaluated
     * left to right as written in the specification.
     * ------------------------------------------------------------------ */
    for (i = 0; i < n; ++i) {
        const double a1 = u1[i];
        const double a2 = u2[i];
        double *Ai = A + i * n;

        for (j = 0; j < n; ++j)
            Ai[j] = Ai[j] + a1 * v1[j] + a2 * v2[j];
    }

    /* ------------------------------------------------------------------
     * 2) x[i] += beta * sum_j A[j][i]*y[j]
     *
     * The summation runs over the *columns* of A, i.e. over a strided
     * access of the row-major matrix.  Blocks of consecutive rows are
     * accumulated together, so each row of A is streamed once in blocks
     * of consecutive elements instead of being stepped through with a
     * stride of n.
     *
     * Every accumulator starts at 0.0 and receives the products in
     * increasing j order, so the result is bit for bit the same as the
     * straightforward double loop, and the *sum* is formed before the
     * single multiplication by beta, exactly as specified.
     * ------------------------------------------------------------------ */
    {
        double s[64];          /* accumulators for a block of rows */

        for (i = 0; i < n; i += 64) {
            long i_end = (i + 64 < n) ? i + 64 : n;
            long m = i_end - i;

            for (k = 0; k < m; ++k)
                s[k] = 0.0;

            for (j = 0; j < n; ++j) {
                const double yj = y[j];
                const double *Aj = A + j * n;

                for (k = 0; k < m; ++k)
                    s[k] = s[k] + Aj[i + k] * yj;
            }

            for (k = 0; k < m; ++k)
                x[i + k] = x[i + k] + beta * s[k];
        }
    }

    /* ------------------------------------------------------------------
     * 3) x[i] += z[i]
     * ------------------------------------------------------------------ */
    for (i = 0; i < n; ++i)
        x[i] = x[i] + z[i];

    /* ------------------------------------------------------------------
     * 4) w[i] += alpha * sum_j A[i][j]*x[j]
     *
     * The row of A and the vector x are both traversed sequentially.
     * The inner sum is accumulated first, then scaled by alpha once and
     * added to w[i].
     * ------------------------------------------------------------------ */
    for (i = 0; i < n; ++i) {
        const double *Ai = A + i * n;
        double acc = 0.0;

        for (j = 0; j < n; ++j)
            acc = acc + Ai[j] * x[j];

        w[i] = w[i] + alpha * acc;
    }
}
