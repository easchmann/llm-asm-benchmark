void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y) {
    for (long i = 0; i < n; i++) {
        double sum_A = 0.0;
        double sum_B = 0.0;
        for (long j = 0; j < n; j++) {
            sum_A += A[i * n + j] * x[j];
            sum_B += B[i * n + j] * x[j];
        }
        tmp[i] = sum_A;
        y[i] = alpha * sum_A + beta * sum_B;
    }
}
