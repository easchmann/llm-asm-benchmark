void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y) {
    // Compute tmp = A * x
    for (long i = 0; i < n; ++i) {
        double sum = 0.0;
        const double *Ai = A + i * n;
        for (long j = 0; j < n; ++j) {
            sum += Ai[j] * x[j];
        }
        tmp[i] = sum;
    }

    // Compute y = beta * B * x
    for (long i = 0; i < n; ++i) {
        double sum = 0.0;
        const double *Bi = B + i * n;
        for (long j = 0; j < n; ++j) {
            sum += Bi[j] * x[j];
        }
        y[i] = beta * sum;
    }

    // Add alpha * tmp to y
    for (long i = 0; i < n; ++i) {
        y[i] += alpha * tmp[i];
    }
}
