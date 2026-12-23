void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
{
    for (long i = 0; i < n; i++) {
        const long base = i * n;
        double sumA = 0.0;
        double sumB = 0.0;

        for (long j = 0; j < n; j++) {
            sumA += A[base + j] * x[j];
            sumB += B[base + j] * x[j];
        }

        tmp[i] = sumA;
        y[i] = alpha * sumA + beta * sumB;
    }
}
