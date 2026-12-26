void jacobi2d(long tsteps, long n, double *A, double *B)
{
    double *restrict a = A;
    double *restrict b = B;

    for (long t = 0; t < tsteps; ++t) {
        for (long i = 1; i < n - 1; ++i) {
            const double *prev = a + (i - 1) * n;
            const double *row  = a + i * n;
            const double *next = a + (i + 1) * n;
            double *out = b + i * n;

            for (long j = 1; j < n - 1; ++j) {
                out[j] = 0.2 * (row[j] + row[j - 1] + row[j + 1]
                                + next[j] + prev[j]);
            }
        }

        for (long i = 1; i < n - 1; ++i) {
            const double *prev = b + (i - 1) * n;
            const double *row  = b + i * n;
            const double *next = b + (i + 1) * n;
            double *out = a + i * n;

            for (long j = 1; j < n - 1; ++j) {
                out[j] = 0.2 * (row[j] + row[j - 1] + row[j + 1]
                                + next[j] + prev[j]);
            }
        }
    }
}
