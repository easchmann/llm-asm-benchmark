void syrk(long n, long m, double alpha, double beta, double *restrict C, const double *restrict A) {
    /* Scale the lower triangle of C by beta */
    if (beta != 1.0) {
        for (long i = 0; i < n; ++i) {
            long i_n = i * n;
            for (long j = 0; j <= i; ++j) {
                C[i_n + j] *= beta;
            }
        }
    }

    /* Accumulate alpha * A * A^T into the lower triangle of C */
    if (alpha != 0.0) {
        for (long k = 0; k < m; ++k) {
            for (long i = 0; i < n; ++i) {
                double aik = A[i * m + k];
                if (aik != 0.0) {
                    long i_n = i * n;
                    for (long j = 0; j <= i; ++j) {
                        C[i_n + j] += alpha * aik * A[j * m + k];
                    }
                }
            }
        }
    }
}
