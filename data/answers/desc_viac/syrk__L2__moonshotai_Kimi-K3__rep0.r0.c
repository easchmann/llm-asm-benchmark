void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
{
    for (long i = 0; i < n; i++) {
        double *ci = C + i * n;
        const double *ai = A + i * m;
        for (long j = 0; j <= i; j++) {
            const double *aj = A + j * m;
            double sum = 0.0;
            for (long k = 0; k < m; k++) {
                sum += ai[k] * aj[k];
            }
            ci[j] = alpha * sum + beta * ci[j];
        }
    }
}
