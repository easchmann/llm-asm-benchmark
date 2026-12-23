void jacobi2d(long tsteps, long n, double *A, double *B)
{
    double *restrict a = A;
    double *restrict b = B;

    for (long t = 0; t < tsteps; ++t) {
        for (long i = 1; i < n - 1; ++i) {
            const double *arow = a + i * n;
            const double *aup = a + (i - 1) * n;
            const double *adown = a + (i + 1) * n;
            double *brow = b + i * n;

            for (long j = 1; j < n - 1; ++j) {
                brow[j] = 0.2 * (arow[j] + arow[j - 1] + arow[j + 1] +
                                  adown[j] + aup[j]);
            }
        }

        for (long i = 1; i < n - 1; ++i) {
            double *arow = a + i * n;
            const double *brow = b + i * n;
            const double *bup = b + (i - 1) * n;
            const double *bdown = b + (i + 1) * n;

            for (long j = 1; j < n - 1; ++j) {
                arow[j] = 0.2 * (brow[j] + brow[j - 1] + brow[j + 1] +
                                  bdown[j] + bup[j]);
            }
        }
    }
}
