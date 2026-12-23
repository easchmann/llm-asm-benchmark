void syrk(long n, long m, double alpha, double beta, double *C, const double *A) {
    for (long i = 0; i < n; i++) {
        for (long j = 0; j <= i; j++) {
            double sum = 0.0;
            const double *Ai = A + i * m;
            const double *Aj = A + j * m;
            for (long k = 0; k < m; k++) {
                sum += Ai[k] * Aj[k];
            }
            long idx = i * n + j;
            C[idx] = beta * C[idx] + alpha * sum;
        }
    }
}
