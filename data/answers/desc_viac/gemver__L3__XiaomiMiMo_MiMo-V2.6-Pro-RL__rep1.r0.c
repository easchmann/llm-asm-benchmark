/* gemver: A += u1*v1^T + u2*v2^T ; x += beta*A^T*y + z ; w += alpha*A*x */

void gemver(long n, double alpha, double beta,
            double *A, const double *u1, const double *v1,
            const double *u2, const double *v2,
            double *w, double *x,
            const double *y, const double *z)
{
    long i, j;

    /* The contract guarantees n >= 1; guard anyway for safety. */
    if (n <= 0) {
        return;
    }

    /* ------------------------------------------------------------------ *
     * 1) Update A with the two outer products.
     *    A[i][j] = A[i][j] + u1[i]*v1[j] + u2[i]*v2[j]
     * Row-major, so the inner loop runs contiguously over one row.
     * ------------------------------------------------------------------ */
    for (i = 0; i < n; ++i) {
        double *Ai = A + i * n;
        const double a1 = u1[i];
        const double a2 = u2[i];
        for (j = 0; j < n; ++j) {
            Ai[j] = Ai[j] + a1 * v1[j] + a2 * v2[j];
        }
    }

    /* ------------------------------------------------------------------ *
     * 2) x += beta * (A^T * y)  then  x += z   (A is the updated A).
     *    x[i] += beta * sum_j A[j][i] * y[j]
     * The accumulation is done with the transpose loop: for a fixed j the
     * inner loop walks the contiguous row A[j][0..n-1] and touches every
     * x[i] once, while the per-element summation order over j is preserved.
     * ------------------------------------------------------------------ */
    for (j = 0; j < n; ++j) {
        const double *Aj = A + j * n;
        const double yj = y[j];
        for (i = 0; i < n; ++i) {
            x[i] = x[i] + (beta * Aj[i]) * yj;
        }
    }

    for (i = 0; i < n; ++i) {
        x[i] = x[i] + z[i];
    }

    /* ------------------------------------------------------------------ *
     * 3) w += alpha * (A * x)  with the updated A and updated x.
     *    w[i] += alpha * sum_j A[i][j] * x[j]
     * Row-major: the inner loop walks one contiguous row of A.
     * ------------------------------------------------------------------ */
    for (i = 0; i < n; ++i) {
        const double *Ai = A + i * n;
        double wi = w[i];
        for (j = 0; j < n; ++j) {
            wi = wi + (alpha * Ai[j]) * x[j];
        }
        w[i] = wi;
    }
}
