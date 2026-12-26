void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
{
    for (long i = 0; i < n; ++i) {
        const double *ai = A + i * m;
        double *ci = C + i * n;

        for (long j = 0; j <= i; ++j) {
            const double *aj = A + j * m;
            double sum = 0.0;

            for (long k = 0; k < m; ++k) {
                sum += ai[k] * aj[k];
            }

            ci[j] = beta * ci[j] + alpha * sum;
        }
    }
}
