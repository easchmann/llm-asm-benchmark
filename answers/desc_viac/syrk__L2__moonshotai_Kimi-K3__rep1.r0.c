void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
{
    for (long i = 0; i < n; ++i) {
        double *crow = C + i * n;
        const double *arow = A + i * m;

        for (long j = 0; j <= i; ++j) {
            const double *brow = A + j * m;
            double sum = 0.0;

            for (long k = 0; k < m; ++k) {
                sum += arow[k] * brow[k];
            }

            crow[j] = alpha * sum + beta * crow[j];
        }
    }
}
