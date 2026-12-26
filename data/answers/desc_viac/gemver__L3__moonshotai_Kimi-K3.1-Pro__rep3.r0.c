void gemver(long n, double alpha, double beta, double *A, const double *u1,
            const double *v1, const double *u2, const double *v2, double *w,
            double *x, const double *y, const double *z)
{
    for (long i = 0; i < n; ++i) {
        double *row = A + i * n;
        const double a = u1[i];
        const double b = u2[i];

        for (long j = 0; j < n; ++j) {
            row[j] += a * v1[j] + b * v2[j];
        }
    }

    for (long i = 0; i < n; ++i) {
        double sum = 0.0;

        for (long j = 0; j < n; ++j) {
            sum += A[j * n + i] * y[j];
        }

        x[i] += beta * sum + z[i];
    }

    for (long i = 0; i < n; ++i) {
        const double *row = A + i * n;
        double sum = 0.0;

        for (long j = 0; j < n; ++j) {
            sum += row[j] * x[j];
        }

        w[i] += alpha * sum;
    }
}
