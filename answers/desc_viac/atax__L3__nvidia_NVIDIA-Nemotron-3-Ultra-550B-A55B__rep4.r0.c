void atax(long m, long n, const double *A, const double *x, double *y, double *tmp) {
    /* tmp = A * x */
    for (long i = 0; i < m; ++i) {
        double sum = 0.0;
        const double *row = A + i * n;
        for (long j = 0; j < n; ++j) {
            sum += row[j] * x[j];
        }
        tmp[i] = sum;
    }

    /* y = A^T * tmp */
    for (long j = 0; j < n; ++j) {
        y[j] = 0.0;
    }

    for (long i = 0; i < m; ++i) {
        double tmp_i = tmp[i];
        const double *row = A + i * n;
        for (long j = 0; j < n; ++j) {
            y[j] += row[j] * tmp_i;
        }
    }
}
