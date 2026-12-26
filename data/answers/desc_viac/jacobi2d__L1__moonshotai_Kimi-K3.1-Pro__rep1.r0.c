void jacobi2d(long tsteps, long n, double *A, double *B)
{
    double *restrict a = A;
    double *restrict b = B;

    for (long t = 0; t < tsteps; ++t) {
        for (long i = 1; i < n - 1; ++i) {
            const long row = i * n;
            const long prev_row = row - n;
            const long next_row = row + n;

            for (long j = 1; j < n - 1; ++j) {
                const long k = row + j;
                b[k] = 0.2 * (a[k] + a[k - 1] + a[k + 1]
                              + a[next_row + j] + a[prev_row + j]);
            }
        }

        for (long i = 1; i < n - 1; ++i) {
            const long row = i * n;
            const long prev_row = row - n;
            const long next_row = row + n;

            for (long j = 1; j < n - 1; ++j) {
                const long k = row + j;
                a[k] = 0.2 * (b[k] + b[k - 1] + b[k + 1]
                              + b[next_row + j] + b[prev_row + j]);
            }
        }
    }
}
