void trmm(long m, long n, double alpha, const double *A, double *B)
{
    for (long i = 0; i < m; ++i) {
        double *Bi = B + i * n;

        /* Bi[j] += sum_{k=i+1}^{m-1} A[k][i] * B[k][j]
           Rows k > i have not been modified yet, so in-place update is safe. */
        for (long k = i + 1; k < m; ++k) {
            const double a_ki = A[k * m + i];
            const double *Bk = B + k * n;
            for (long j = 0; j < n; ++j) {
                Bi[j] += a_ki * Bk[j];
            }
        }

        /* Bi[j] = alpha * Bi[j] */
        for (long j = 0; j < n; ++j) {
            Bi[j] = alpha * Bi[j];
        }
    }
}
