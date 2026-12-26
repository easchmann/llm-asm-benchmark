void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y) {
    long i, j;

    /* Compute tmp = A * x */
    for (i = 0; i < n; ++i) {
        double sum = 0.0;
        for (j = 0; j < n; ++j) {
            sum += A[i * n + j] * x[j];
        }
        tmp[i] = sum;
    }

    /* Compute y = beta * B * x */
    for (i = 0; i < n; ++i) {
        double sum = 0.0;
        for (j = 0; j < n; ++j) {
            sum += B[i * n + j] * x[j];
        }
        y[i] = beta * sum;
    }

    /* y += alpha * tmp */
    for (i = 0; i < n; ++i) {
        y[i] += alpha * tmp[i];
    }
}
