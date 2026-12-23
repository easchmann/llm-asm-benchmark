void gemver(long n, double alpha, double beta, double *A, const double *u1, const double *v1, const double *u2, const double *v2, double *w, double *x, const double *y, const double *z)
{
    long i, j;

    /* A[i][j] += u1[i] * v1[j] + u2[i] * v2[j] */
    for (i = 0; i < n; i++) {
        double *Ai = A + i * n;
        double a = u1[i];
        double b = u2[i];
        for (j = 0; j < n; j++)
            Ai[j] += a * v1[j] + b * v2[j];
    }

    /* x[i] += beta * sum_j A[j][i] * y[j]  (A^T * y) */
    for (i = 0; i < n; i++) {
        double sum = 0.0;
        for (j = 0; j < n; j++)
            sum += A[j * n + i] * y[j];
        x[i] += beta * sum;
    }

    /* x[i] += z[i] */
    for (i = 0; i < n; i++)
        x[i] += z[i];

    /* w[i] += alpha * sum_j A[i][j] * x[j]  (A * x) */
    for (i = 0; i < n; i++) {
        const double *Ai = A + i * n;
        double sum = 0.0;
        for (j = 0; j < n; j++)
            sum += Ai[j] * x[j];
        w[i] += alpha * sum;
    }
}
