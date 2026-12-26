void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
{
    for (long i = 0; i < n; i++) {
        const long row = i * n;
        double sum_a = 0.0;
        double sum_b = 0.0;

        for (long j = 0; j < n; j++) {
            const double xj = x[j];
            sum_a = A[row + j] * xj + sum_a;
            sum_b = B[row + j] * xj + sum_b;
        }

        tmp[i] = sum_a;
        y[i] = alpha * sum_a + beta * sum_b;
    }
}
