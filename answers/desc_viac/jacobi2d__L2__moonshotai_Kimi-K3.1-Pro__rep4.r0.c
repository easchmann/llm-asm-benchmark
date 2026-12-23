void jacobi2d(long tsteps, long n, double *A, double *B)
{
    double *restrict a = A;
    double *restrict b = B;
    const long last = n - 1;

    for (long t = 0; t < tsteps; ++t) {
        for (long i = 1; i < last; ++i) {
            const double *a_row = a + i * n;
            const double *a_above = a_row - n;
            const double *a_below = a_row + n;
            double *b_row = b + i * n;

            for (long j = 1; j < last; ++j) {
                b_row[j] = 0.2 * (a_row[j]
                                + a_row[j - 1]
                                + a_row[j + 1]
                                + a_above[j]
                                + a_below[j]);
            }
        }

        for (long i = 1; i < last; ++i) {
            const double *b_row = b + i * n;
            const double *b_above = b_row - n;
            const double *b_below = b_row + n;
            double *a_row = a + i * n;

            for (long j = 1; j < last; ++j) {
                a_row[j] = 0.2 * (b_row[j]
                                + b_row[j - 1]
                                + b_row[j + 1]
                                + b_above[j]
                                + b_below[j]);
            }
        }
    }
}
