void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
{
    for (long i = 0; i < n; ++i) {
        double * const Ci = C + i * n;
        const double * const Ai = A + i * m;

        for (long j = 0; j <= i; ++j)
            Ci[j] *= beta;

        for (long j = 0; j <= i; ++j) {
            const double * const Aj = A + j * m;
            double cij = Ci[j];

            for (long k = 0; k < m; ++k)
                cij += alpha * Ai[k] * Aj[k];

            Ci[j] = cij;
        }
    }
}
