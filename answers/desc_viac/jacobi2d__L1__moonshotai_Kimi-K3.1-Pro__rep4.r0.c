void jacobi2d(long tsteps, long n, double *A, double *B)
{
    long t, i, j;

    for (t = 0; t < tsteps; ++t) {
        for (i = 1; i < n - 1; ++i) {
            const double *a_prev = A + (i - 1) * n;
            const double *a_cur  = A + i * n;
            const double *a_next = A + (i + 1) * n;
            double *b_cur = B + i * n;

            for (j = 1; j < n - 1; ++j) {
                b_cur[j] = 0.2 * (a_cur[j] + a_cur[j - 1]
                                  + a_cur[j + 1] + a_next[j]
                                  + a_prev[j]);
            }
        }

        for (i = 1; i < n - 1; ++i) {
            const double *b_prev = B + (i - 1) * n;
            const double *b_cur  = B + i * n;
            const double *b_next = B + (i + 1) * n;
            double *a_cur = A + i * n;

            for (j = 1; j < n - 1; ++j) {
                a_cur[j] = 0.2 * (b_cur[j] + b_cur[j - 1]
                                  + b_cur[j + 1] + b_next[j]
                                  + b_prev[j]);
            }
        }
    }
}
