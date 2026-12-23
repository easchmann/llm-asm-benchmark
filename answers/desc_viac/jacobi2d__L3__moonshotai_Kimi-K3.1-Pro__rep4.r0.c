void jacobi2d(long tsteps, long n, double *A, double *B)
{
    double *restrict a = A;
    double *restrict b = B;
    const long last = n - 1;

    for (long t = 0; t < tsteps; ++t) {
        for (long i = 1; i < last; ++i) {
            const long row = i * n;
            const long up = row - n;
            const long down = row + n;

            for (long j = 1; j < last; ++j) {
                const long k = row + j;
                b[k] = 0.2 * (a[k] + a[k - 1] + a[k + 1]
                              + a[up + j] + a[down + j]);
            }
        }

        for (long i = 1; i < last; ++i) {
            const long row = i * n;
            const long up = row - n;
            const long down = row + n;

            for (long j = 1; j < last; ++j) {
                const long k = row + j;
                a[k] = 0.2 * (b[k] + b[k - 1] + b[k + 1]
                              + b[up + j] + b[down + j]);
            }
        }
    }
}
