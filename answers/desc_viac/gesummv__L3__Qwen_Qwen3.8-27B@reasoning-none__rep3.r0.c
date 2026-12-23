void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
{
    for (long i = 0; i < n; i++) {
        double ax = 0.0;
        double bx = 0.0;
        const double *Arow = A + i * n;
        const double *Brow = B + i * n;
        for (long j = 0; j < n; j++) {
            ax += Arow[j] * x[j];
            bx += Brow[j] * x[j];
        }
        y[i] = alpha * ax + beta * bx;
    }
}
