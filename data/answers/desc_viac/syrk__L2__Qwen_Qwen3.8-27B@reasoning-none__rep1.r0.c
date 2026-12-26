void syrk(long n, long m, double alpha, double beta, double *C, const double *A) {
    long i, j, k;
    for (i = 0; i < n; i++) {
        for (j = 0; j <= i; j++) {
            double sum = 0.0;
            for (k = 0; k < m; k++) {
                sum += A[i * m + k] * A[j * m + k];
            }
            C[i * n + j] = alpha * sum + beta * C[i * n + j];
        }
    }
}
