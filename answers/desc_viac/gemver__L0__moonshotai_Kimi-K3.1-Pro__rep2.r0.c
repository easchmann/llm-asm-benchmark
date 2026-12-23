void gemver(long n, double alpha, double beta, double *A, const double *u1,
            const double *v1, const double *u2, const double *v2, double *w,
            double *x, const double *y, const double *z)
{
    for (long i = 0; i < n; i++) {
        double *row = A + i * n;
        const double u1i = u1[i];
        const double u2i = u2[i];

        for (long j = 0; j < n; j++) {
            row[j] = row[j] + u1i * v1[j] + u2i * v2[j];
        }
    }

    for (long i = 0; i < n; i++) {
        double xi = x[i];

        for (long j = 0; j < n; j++) {
            xi = xi + beta * A[j * n + i] * y[j];
        }

        x[i] = xi;
    }

    for (long i = 0; i < n; i++) {
        x[i] = x[i] + z[i];
    }

    for (long i = 0; i < n; i++) {
        const double *row = A + i * n;
        double wi = w[i];

        for (long j = 0; j < n; j++) {
            wi = wi + alpha * row[j] * x[j];
        }

        w[i] = wi;
    }
}
