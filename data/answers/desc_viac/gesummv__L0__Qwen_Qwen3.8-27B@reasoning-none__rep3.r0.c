void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y) {
    for (long i = 0; i < n; i++) {
        double tmp_val = 0.0;
        double y_val = 0.0;
        for (long j = 0; j < n; j++) {
            tmp_val += A[i * n + j] * x[j];
            y_val += B[i * n + j] * x[j];
        }
        tmp[i] = tmp_val;
        y[i] = alpha * tmp_val + beta * y_val;
    }
}
