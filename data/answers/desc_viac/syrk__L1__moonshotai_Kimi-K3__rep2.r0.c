void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
{
    for (long i = 0; i < n; i++) {
        const double *Ai = A + i * m;
        double *Ci = C + i * n;
        for (long j = 0; j <= i; j++) {
            const double *Aj = A + j * m;
            double s0 = 0.0, s1 = 0.0, s2 = 0.0, s3 = 0.0;
            long k = 0;
            for (; k + 4 <= m; k += 4) {
                s0 += Ai[k]     * Aj[k];
                s1 += Ai[k + 1] * Aj[k + 1];
                s2 += Ai[k + 2] * Aj[k + 2];
                s3 += Ai[k + 3] * Aj[k + 3];
            }
            for (; k < m; k++) {
                s0 += Ai[k] * Aj[k];
            }
            Ci[j] = beta * Ci[j] + alpha * ((s0 + s1) + (s2 + s3));
        }
    }
}
