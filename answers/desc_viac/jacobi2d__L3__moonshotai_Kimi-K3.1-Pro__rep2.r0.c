void jacobi2d(long tsteps, long n, double *A, double *B)
{
    double *restrict a = A;
    double *restrict b = B;
    const long last = n - 1;

    for (long t = 0; t < tsteps; ++t) {
        for (long i = 1; i < last; ++i) {
            const double *prev = a + (i - 1) * n;
            const double *cur = a + i * n;
            const double *next = a + (i + 1) * n;
            double *out = b + i * n;

            for (long j = 1; j < last; ++j) {
                out[j] = 0.2 * (cur[j] + cur[j - 1] + cur[j + 1]
                                + next[j] + prev[j]);
            }
        }

        for (long i = 1; i < last; ++i) {
            const double *prev = b + (i - 1) * n;
            const double *cur = b + i * n;
            const double *next = b + (i + 1) * n;
            double *out = a + i * n;

            for (long j = 1; j < last; ++j) {
                out[j] = 0.2 * (cur[j] + cur[j - 1] + cur[j + 1]
                                + next[j] + prev[j]);
            }
        }
    }
}
