void jacobi2d(long tsteps, long n, double *A, double *B)
{
    for (long t = 0; t < tsteps; ++t) {
        for (long i = 1; i < n - 1; ++i) {
            const double *a_up = A + (i - 1) * n;
            const double *a = A + i * n;
            const double *a_down = A + (i + 1) * n;
            double *b = B + i * n;

            for (long j = 1; j < n - 1; ++j) {
                b[j] = 0.2 * (a[j] + a[j - 1] + a[j + 1]
                              + a_down[j] + a_up[j]);
            }
        }

        for (long i = 1; i < n - 1; ++i) {
            const double *b_up = B + (i - 1) * n;
            const double *b = B + i * n;
            const double *b_down = B + (i + 1) * n;
            double *a = A + i * n;

            for (long j = 1; j < n - 1; ++j) {
                a[j] = 0.2 * (b[j] + b[j - 1] + b[j + 1]
                              + b_down[j] + b_up[j]);
            }
        }
    }
}
