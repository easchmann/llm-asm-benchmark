void gesummv(long n, double alpha, double beta,
             const double *A, const double *B,
             double *tmp, const double *x, double *y)
{
    for (long i = 0; i < n; i++) {
        double t = 0.0;
        double s = 0.0;
        const double *rowA = A + i * n;
        const double *rowB = B + i * n;
        for (long j = 0; j < n; j++) {
            t += rowA[j] * x[j];
            s += rowB[j] * x[j];
        }
        tmp[i] = t;
        y[i] = alpha * t + beta * s;
    }
}
