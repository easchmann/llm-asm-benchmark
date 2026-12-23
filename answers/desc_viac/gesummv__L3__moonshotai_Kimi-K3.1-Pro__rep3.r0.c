void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
{
    for (long i = 0; i < n; ++i) {
        double sum_a = 0.0;
        double sum_b = 0.0;
        const long row = i * n;

        for (long j = 0; j < n; ++j) {
            sum_a += A[row + j] * x[j];
            sum_b += B[row + j] * x[j];
        }

        tmp[i] = alpha * sum_a;
        y[i] = tmp[i] + beta * sum_b;
    }
}
