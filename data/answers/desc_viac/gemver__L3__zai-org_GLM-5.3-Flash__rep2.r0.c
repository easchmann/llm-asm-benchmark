void gemver(long n, double alpha, double beta, double *A, const double *u1, const double *v1, const double *u2, const double *v2, double *w, double *x, const double *y, const double *z)
{
    long i, j;

    /* Phase 1: A = A + u1*v1^T + u2*v2^T */
    for (i = 0; i < n; i++) {
        double a1 = u1[i];
        double a2 = u2[i];
        double *Ai = A + i * n;
        for (j = 0; j < n; j++) {
            Ai[j] += a1 * v1[j] + a2 * v2[j];
        }
    }

    /* Phase 2: x = x + beta * A^T * y + z
       (uses the updated A; per row i of x we need column i of A) */
    for (i = 0; i < n; i++) {
        double sum = 0.0;
        for (j = 0; j < n; j++) {
            sum += A[j * n + i] * y[j];
        }
        x[i] += beta * sum + z[i];
    }

    /* Phase 3: w = w + alpha * A * x
       (uses the updated A and the updated x) */
    for (i = 0; i < n; i++) {
        const double *Ai = A + i * n;
        double sum = 0.0;
        for (j = 0; j < n; j++) {
            sum += Ai[j] * x[j];
        }
        w[i] += alpha * sum;
    }
}
