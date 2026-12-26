void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
{
    for (long i = 0; i < n; i++) {
        const double *a = A + (size_t)i * (size_t)n;
        const double *b = B + (size_t)i * (size_t)n;
        double t = 0.0;
        double s = 0.0;
        for (long j = 0; j < n; j++) {
            double xj = x[j];
            t += a[j] * xj;
            s += b[j] * xj;
        }
        tmp[i] = t;
        y[i] = alpha * t + beta * s;
    }
}
