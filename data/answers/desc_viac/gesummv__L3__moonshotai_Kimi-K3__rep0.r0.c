void gesummv(long n, double alpha, double beta,
             const double *A, const double *B,
             double *tmp, const double *x, double *y)
{
    for (long i = 0; i < n; i++) {
        const double *rowA = A + i * n;
        const double *rowB = B + i * n;
        double sumA = 0.0;
        double sumB = 0.0;
        for (long j = 0; j < n; j++) {
            double xj = x[j];
            sumA += rowA[j] * xj;
            sumB += rowB[j] * xj;
        }
        tmp[i] = sumA;
        y[i] = alpha * sumA + beta * sumB;
    }
}
