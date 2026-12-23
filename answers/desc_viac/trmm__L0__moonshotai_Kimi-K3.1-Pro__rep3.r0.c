void trmm(long m, long n, double alpha, const double *A, double *B)
{
    for (long i = 0; i < m; ++i) {
        double *b_i = B + i * n;

        for (long k = i + 1; k < m; ++k) {
            const double a_ki = A[k * m + i];
            const double *b_k = B + k * n;

            for (long j = 0; j < n; ++j)
                b_i[j] += a_ki * b_k[j];
        }

        for (long j = 0; j < n; ++j)
            b_i[j] = alpha * b_i[j];
    }
}
