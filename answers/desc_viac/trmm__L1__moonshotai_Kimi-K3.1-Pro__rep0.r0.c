void trmm(long m, long n, double alpha, const double *A, double *B)
{
    for (long i = 0; i < m; ++i) {
        double *bi = B + i * n;

        for (long k = i + 1; k < m; ++k) {
            const double a_ki = A[k * m + i];
            const double *bk = B + k * n;

            for (long j = 0; j < n; ++j) {
                bi[j] += a_ki * bk[j];
            }
        }

        for (long j = 0; j < n; ++j) {
            bi[j] = alpha * bi[j];
        }
    }
}
