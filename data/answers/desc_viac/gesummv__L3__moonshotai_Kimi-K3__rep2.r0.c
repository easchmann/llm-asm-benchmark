void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
{
    for (long i = 0; i < n; i++) {
        const double *Arow = A + (size_t)i * (size_t)n;
        const double *Brow = B + (size_t)i * (size_t)n;
        double sumA = 0.0;
        double sumB = 0.0;

        for (long j = 0; j < n; j++) {
            sumA += Arow[j] * x[j];
            sumB += Brow[j] * x[j];
        }

        tmp[i] = sumA;
        y[i] = alpha * tmp[i] + beta * sumB;
    }
}
