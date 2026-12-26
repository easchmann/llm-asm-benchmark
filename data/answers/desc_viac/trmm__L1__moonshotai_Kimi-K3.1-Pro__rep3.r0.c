void trmm(long m, long n, double alpha, const double *A, double *B)
{
    for (long i = 0; i < m; ++i) {
        double *b_row = B + i * n;

        for (long j = 0; j < n; ++j) {
            double sum = b_row[j];

            for (long k = i + 1; k < m; ++k) {
                sum += A[k * m + i] * B[k * n + j];
            }

            b_row[j] = alpha * sum;
        }
    }
}
