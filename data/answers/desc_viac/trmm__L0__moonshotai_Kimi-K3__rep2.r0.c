void trmm(long m, long n, double alpha, const double *A, double *B)
{
    const double *restrict a = A;

    for (long i = 0; i < m; ++i) {
        double *restrict bi = B + i * n;

        for (long k = i + 1; k < m; ++k) {
            const double a_ki = a[k * m + i];
            const double *restrict bk = B + k * n;

            for (long j = 0; j < n; ++j)
                bi[j] += a_ki * bk[j];
        }

        for (long j = 0; j < n; ++j)
            bi[j] = alpha * bi[j];
    }
}
