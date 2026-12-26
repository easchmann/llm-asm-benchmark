void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
{
    for (long i = 0; i < n; i++) {
        const double *Arow = A + i * n;
        const double *Brow = B + i * n;
        double sum_a = 0.0;
        double sum_b = 0.0;

        for (long j = 0; j < n; j++) {
            double xj = x[j];
            sum_a += Arow[j] * xj;
            sum_b += Brow[j] * xj;
        }

        tmp[i] = sum_a;
        y[i] = alpha * sum_a + beta * sum_b;
    }
}
