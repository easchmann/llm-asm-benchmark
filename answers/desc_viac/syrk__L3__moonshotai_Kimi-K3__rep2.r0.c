void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
{
    for (long i = 0; i < n; ++i) {
        const double *Ai = A + i * n;
        double *Ci = C + i * n;
        const long cols = i + 1;

        for (long j = 0; j < cols; ++j)
            Ci[j] *= beta;

        for (long k = 0; k < m; ++k) {
            const double aik = alpha * Ai[k];
            const double *Aj = A + k;
            for (long j = 0; j < cols; ++j)
                Ci[j] += aik * Aj[j * m];
        }
    }
}
