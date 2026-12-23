void gemver(long n, double alpha, double beta, double *A,
            const double *u1, const double *v1,
            const double *u2, const double *v2,
            double *w, double *x, const double *y, const double *z)
{
    /* A = A + u1*v1^T + u2*v2^T */
    for (long i = 0; i < n; ++i) {
        double *row = A + i * n;
        const double u1_i = u1[i];
        const double u2_i = u2[i];

        for (long j = 0; j < n; ++j) {
            row[j] += u1_i * v1[j] + u2_i * v2[j];
        }
    }

    /* x = x + beta*A^T*y + z */
    for (long j = 0; j < n; ++j) {
        double sum = 0.0;

        for (long i = 0; i < n; ++i) {
            sum += A[i * n + j] * y[i];
        }

        x[j] += beta * sum + z[j];
    }

    /* w = w + alpha*A*x */
    for (long i = 0; i < n; ++i) {
        const double *row = A + i * n;
        double sum = 0.0;

        for (long j = 0; j < n; ++j) {
            sum += row[j] * x[j];
        }

        w[i] += alpha * sum;
    }
}
