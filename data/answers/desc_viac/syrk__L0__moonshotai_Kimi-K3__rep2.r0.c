void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
{
    for (long i = 0; i < n; i++) {
        double *Ci = C + i * n;
        const double *Ai = A + i * m;

        for (long j = 0; j <= i; j++)
            Ci[j] *= beta;

        for (long k = 0; k < m; k++) {
            const double aik = alpha * Ai[k];
            const double *Aj = A;
            for (long j = 0; j <= i; j++, Aj += m)
                Ci[j] += aik * Aj[k];
        }
    }
}
