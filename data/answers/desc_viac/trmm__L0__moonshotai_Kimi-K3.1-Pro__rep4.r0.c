void trmm(long m, long n, double alpha, const double *A, double *B)
{
    for (long i = 0; i < m; ++i) {
        double *out = B + i * n;

        for (long j = 0; j < n; ++j) {
            double value = out[j];

            for (long k = i + 1; k < m; ++k) {
                value += A[k * m + i] * B[k * n + j];
            }

            out[j] = alpha * value;
        }
    }
}
