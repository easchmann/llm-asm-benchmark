void jacobi2d(long tsteps, long n, double *A, double *B)
{
    double *restrict a = A;
    double *restrict b = B;
    const long end = n - 1;

    for (long t = 0; t < tsteps; ++t) {
        for (long i = 1; i < end; ++i) {
            const long row = i * n;

            for (long j = 1; j < end; ++j) {
                const long k = row + j;
                b[k] = 0.2 * (a[k] + a[k - 1] + a[k + 1]
                              + a[k + n] + a[k - n]);
            }
        }

        for (long i = 1; i < end; ++i) {
            const long row = i * n;

            for (long j = 1; j < end; ++j) {
                const long k = row + j;
                a[k] = 0.2 * (b[k] + b[k - 1] + b[k + 1]
                              + b[k + n] + b[k - n]);
            }
        }
    }
}
