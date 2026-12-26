void gemver(long n, double alpha, double beta, double *A,
            const double *u1, const double *v1,
            const double *u2, const double *v2,
            double *w, double *x, const double *y, const double *z)
{
    long i, j;

    /* A = A + u1*v1^T + u2*v2^T */
    for (i = 0; i < n; i++) {
        double a = u1[i];
        double b = u2[i];
        double *Ai = A + i * n;
        for (j = 0; j < n; j++) {
            Ai[j] = Ai[j] + a * v1[j] + b * v2[j];
        }
    }

    /* x = x + beta * A^T * y, then x = x + z */
    for (i = 0; i < n; i++) {
        for (j = 0; j < n; j++) {
            x[i] = x[i] + beta * A[j * n + i] * y[j];
        }
        x[i] = x[i] + z[i];
    }

    /* w = w + alpha * A * x */
    for (i = 0; i < n; i++) {
        const double *Ai = A + i * n;
        for (j = 0; j < n; j++) {
            w[i] = w[i] + alpha * Ai[j] * x[j];
        }
    }
}
