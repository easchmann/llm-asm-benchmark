void trmm(long m, long n, double alpha, const double *A, double *B)
{
    for (long i = 0; i < m; ++i) {
        double *const bi = B + i * n;

        for (long k = i + 1; k < m; ++k) {
            const double a = A[k * m + i];
            const double *const bk = B + k * n;

            for (long j = 0; j < n; ++j)
                bi[j] += a * bk[j];
        }

        for (long j = 0; j < n; ++j)
            bi[j] *= alpha;
    }
}
