void heat3d(long tsteps, long n, double *A, double *B)
{
    double * restrict a = A;
    double * restrict b = B;
    const long plane = n * n;
    const long last = n - 1;

    for (long t = 0; t < tsteps; ++t) {
        for (long i = 1; i < last; ++i) {
            for (long j = 1; j < last; ++j) {
                const long row = (i * n + j) * n;

                for (long k = 1; k < last; ++k) {
                    const long p = row + k;
                    const double c = a[p];

                    b[p] = c + 0.125 * (
                        (a[p - plane] - 2.0 * c + a[p + plane]) +
                        (a[p - n]     - 2.0 * c + a[p + n]) +
                        (a[p - 1]     - 2.0 * c + a[p + 1])
                    );
                }
            }
        }

        for (long i = 1; i < last; ++i) {
            for (long j = 1; j < last; ++j) {
                const long row = (i * n + j) * n;

                for (long k = 1; k < last; ++k) {
                    const long p = row + k;
                    const double c = b[p];

                    a[p] = c + 0.125 * (
                        (b[p - plane] - 2.0 * c + b[p + plane]) +
                        (b[p - n]     - 2.0 * c + b[p + n]) +
                        (b[p - 1]     - 2.0 * c + b[p + 1])
                    );
                }
            }
        }
    }
}
