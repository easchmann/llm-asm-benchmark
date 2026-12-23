void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
{
    for (long i = 0; i < n; i++) {
        const double *Arow = A + i * n;
        const double *Brow = B + i * n;
        double t = 0.0;
        double s = 0.0;
        for (long j = 0; j < n; j++) {
            double xj = x[j];
            t += Arow[j] * xj;
            s += Brow[j] * xj;
        }
        tmp[i] = t;
        y[i] = alpha * t + beta * s;
    }
}
