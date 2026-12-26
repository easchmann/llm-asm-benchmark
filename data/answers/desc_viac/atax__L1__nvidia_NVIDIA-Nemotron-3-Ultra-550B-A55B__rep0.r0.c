void atax(long m, long n, const double *A, const double *x, double *y, double *tmp) {
    // Initialize y to zero
    for (long j = 0; j < n; ++j) {
        y[j] = 0.0;
    }

    // For each row i of A
    for (long i = 0; i < m; ++i) {
        const double *Ai = A + i * n;  // pointer to the start of row i
        double sum = 0.0;

        // Compute tmp[i] = sum_j A[i][j] * x[j]
        for (long j = 0; j < n; ++j) {
            sum += Ai[j] * x[j];
        }
        tmp[i] = sum;

        // Update y: y[j] += A[i][j] * tmp[i]
        for (long j = 0; j < n; ++j) {
            y[j] += Ai[j] * sum;
        }
    }
}
