void gemver(long n, double alpha, double beta, double *A,
            const double *u1, const double *v1,
            const double *u2, const double *v2,
            double *w, double *x, const double *y, const double *z)
{
    long i, j;

    /* A <- A + u1*v1^T + u2*v2^T */
    for (i = 0; i < n; i++) {
        double *row = A + i * n;
        const double a1 = u1[i];
        const double a2 = u2[i];
        for (j = 0; j < n; j++)
            row[j] = row[j] + a1 * v1[j] + a2 * v2[j];
    }

    /* x <- x + beta * A^T * y, i.e. x[i] += beta * sum_j A[j][i]*y[j] */
    for (i = 0; i < n; i++) {
        double s = 0.0;
        for (j = 0; j < n; j++)
            s += A[j * n + i] * y[j];
        x[i] = x[i] + beta * s;
    }

    /* x <- x + z */
    for (i = 0; i < n; i++)
        x[i] = x[i] + z[i];

    /* w <- w + alpha * A * x, i.e. w[i] += alpha * sum_j A[i][j]*x[j] */
    for (i = 0; i < n; i++) {
        const double *row = A + i * n;
        double s = 0.0;
        for (j = 0; j < n; j++)
            s += row[j] * x[j];
        w[i] = w[i] + alpha * s;
    }
}
