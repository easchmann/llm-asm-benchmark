void gemver(long n, double alpha, double beta, double *A, const double *u1, const double *v1, const double *u2, const double *v2, double *w, double *x, const double *y, const double *z)
{
    long i, j;

    /* First update: A = A + u1 * v1^T + u2 * v2^T */
    for (i = 0; i < n; i++) {
        double row_a = A[i * n];
        for (j = 0; j < n; j++) {
            A[i * n + j] = A[i * n + j] + u1[i] * v1[j] + u2[i] * v2[j];
        }
    }

    /* x = x + beta * A^T * y */
    for (i = 0; i < n; i++) {
        double sum = 0.0;
        for (j = 0; j < n; j++) {
            sum += A[j * n + i] * y[j];
        }
        x[i] = x[i] + beta * sum;
    }

    /* x = x + z */
    for (i = 0; i < n; i++) {
        x[i] = x[i] + z[i];
    }

    /* w = w + alpha * A * x */
    for (i = 0; i < n; i++) {
        double sum = 0.0;
        for (j = 0; j < n; j++) {
            sum += A[i * n + j] * x[j];
        }
        w[i] = w[i] + alpha * sum;
    }
}
