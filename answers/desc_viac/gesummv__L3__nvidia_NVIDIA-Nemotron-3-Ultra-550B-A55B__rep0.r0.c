void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
{
    // tmp = A * x
    for (long i = 0; i < n; ++i) {
        double sum = 0.0;
        for (long j = 0; j < n; ++j) {
            sum += A[i * n + j] * x[j];
        }
        tmp[i] = sum;
    }

    // y = beta * (B * x)
    for (long i = 0; i < n; ++i) {
        double sum = 0.0;
        for (long j = 0; j < n; ++j) {
            sum += B[i * n + j] * x[j];
        }
        y[i] = beta * sum;
    }

    // y += alpha * tmp
    for (long i = 0; i < n; ++i) {
        y[i] += alpha * tmp[i];
    }
}
