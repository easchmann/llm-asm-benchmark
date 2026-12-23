void gemver(long n, double alpha, double beta, double *A, const double *u1,
            const double *v1, const double *u2, const double *v2, double *w,
            double *x, const double *y, const double *z)
{
    long i, j;

    /* A = A + u1*v1^T + u2*v2^T */
    for (i = 0; i < n; ++i) {
        double *row = A + i * n;
        const double u1i = u1[i];
        const double u2i = u2[i];

        for (j = 0; j < n; ++j) {
            row[j] += u1i * v1[j] + u2i * v2[j];
        }
    }

    /* x = x + beta*A^T*y + z */
    for (i = 0; i < n; ++i) {
        double sum = 0.0;

        for (j = 0; j < n; ++j) {
            sum += A[j * n + i] * y[j];
        }

        x[i] += beta * sum + z[i];
    }

    /* w = w + alpha*A*x */
    for (i = 0; i < n; ++i) {
        const double *row = A + i * n;
        double sum = 0.0;

        for (j = 0; j < n; ++j) {
            sum += row[j] * x[j];
        }

        w[i] += alpha * sum;
    }
}
