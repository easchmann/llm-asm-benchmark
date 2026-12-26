void gemver(long n, double alpha, double beta, double *A, const double *u1, const double *v1, const double *u2, const double *v2, double *w, double *x, const double *y, const double *z)
{
    long i, j;

    for (i = 0; i < n; ++i) {
        const double u1_i = u1[i];
        const double u2_i = u2[i];

        for (j = 0; j < n; ++j) {
            A[i * n + j] = A[i * n + j]
                         + u1_i * v1[j]
                         + u2_i * v2[j];
        }
    }

    for (i = 0; i < n; ++i) {
        double sum = 0.0;

        for (j = 0; j < n; ++j) {
            sum += A[j * n + i] * y[j];
        }

        x[i] = x[i] + beta * sum;
    }

    for (i = 0; i < n; ++i) {
        x[i] = x[i] + z[i];
    }

    for (i = 0; i < n; ++i) {
        double sum = 0.0;

        for (j = 0; j < n; ++j) {
            sum += A[i * n + j] * x[j];
        }

        w[i] = w[i] + alpha * sum;
    }
}
