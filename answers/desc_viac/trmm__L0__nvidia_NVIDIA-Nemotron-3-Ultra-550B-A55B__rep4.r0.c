void trmm(long m, long n, double alpha, const double *A, double *B) {
    for (long i = 0; i < m; i++) {
        for (long k = i + 1; k < m; k++) {
            double aik = A[k * m + i];
            if (aik != 0.0) {
                for (long j = 0; j < n; j++) {
                    B[i * n + j] += aik * B[k * n + j];
                }
            }
        }
        if (alpha != 1.0) {
            for (long j = 0; j < n; j++) {
                B[i * n + j] *= alpha;
            }
        }
    }
}
