void gemver(long n, double alpha, double beta, double *A, const double *u1, const double *v1, const double *u2, const double *v2, double *w, double *x, const double *y, const double *z)
{
    long i, j;

    /* A = A + u1*v1' + u2*v2' */
    for (i = 0; i < n; i++) {
        double *Arow = A + i * n;
        double s1 = u1[i];
        double s2 = u2[i];
        for (j = 0; j < n; j++)
            Arow[j] = Arow[j] + s1 * v1[j] + s2 * v2[j];
    }

    /* x = x + beta * A' * y */
    for (i = 0; i < n; i++) {
        double acc = x[i];
        for (j = 0; j < n; j++)
            acc = acc + beta * A[j * n + i] * y[j];
        x[i] = acc;
    }

    /* x = x + z */
    for (i = 0; i < n; i++)
        x[i] = x[i] + z[i];

    /* w = w + alpha * A * x */
    for (i = 0; i < n; i++) {
        const double *Arow = A + i * n;
        double acc = w[i];
        for (j = 0; j < n; j++)
            acc = acc + alpha * Arow[j] * x[j];
        w[i] = acc;
    }
}
