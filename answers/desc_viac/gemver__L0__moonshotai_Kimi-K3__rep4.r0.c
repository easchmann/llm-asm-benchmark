void gemver(long n, double alpha, double beta, double *A, const double *u1, const double *v1, const double *u2, const double *v2, double *w, double *x, const double *y, const double *z)
{
    long i, j;

    /* A = A + u1*v1^T + u2*v2^T */
    for (i = 0; i < n; i++) {
        double *Ai = A + i * n;
        double u1i = u1[i];
        double u2i = u2[i];
        for (j = 0; j < n; j++)
            Ai[j] = Ai[j] + u1i * v1[j] + u2i * v2[j];
    }

    /* x = x + beta * A^T * y */
    for (i = 0; i < n; i++) {
        double xi = x[i];
        for (j = 0; j < n; j++)
            xi = xi + beta * A[j * n + i] * y[j];
        x[i] = xi;
    }

    /* x = x + z */
    for (i = 0; i < n; i++)
        x[i] = x[i] + z[i];

    /* w = w + alpha * A * x */
    for (i = 0; i < n; i++) {
        const double *Ai = A + i * n;
        double wi = w[i];
        for (j = 0; j < n; j++)
            wi = wi + alpha * Ai[j] * x[j];
        w[i] = wi;
    }
}
