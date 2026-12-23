void gesummv(long n, double alpha, double beta, const double *A,
             const double *B, double *tmp, const double *x, double *y)
{
    for (long i = 0; i < n; ++i) {
        const double *arow = A + i * n;
        const double *brow = B + i * n;
        double asum = 0.0;
        double bsum = 0.0;

        for (long j = 0; j < n; ++j) {
            asum += arow[j] * x[j];
            bsum += brow[j] * x[j];
        }

        tmp[i] = asum;
        y[i] = alpha * asum + beta * bsum;
    }
}
