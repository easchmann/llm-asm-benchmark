void gemver(long n, double alpha, double beta, double *A, const double *u1, const double *v1, const double *u2, const double *v2, double *w, double *x, const double *y, const double *z)
{
    for (long i = 0; i < n; i++) {
        double u1i = u1[i];
        double u2i = u2[i];
        double *Ai = A + i * n;
        for (long j = 0; j < n; j++)
            Ai[j] = Ai[j] + u1i * v1[j] + u2i * v2[j];
    }

    for (long i = 0; i < n; i++) {
        double xi = x[i];
        for (long j = 0; j < n; j++)
            xi = xi + beta * A[j * n + i] * y[j];
        x[i] = xi;
    }

    for (long i = 0; i < n; i++)
        x[i] = x[i] + z[i];

    for (long i = 0; i < n; i++) {
        double wi = w[i];
        const double *Ai = A + i * n;
        for (long j = 0; j < n; j++)
            wi = wi + alpha * Ai[j] * x[j];
        w[i] = wi;
    }
}
