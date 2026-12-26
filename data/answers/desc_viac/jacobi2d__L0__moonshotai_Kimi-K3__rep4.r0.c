void jacobi2d(long tsteps, long n, double *A, double *B)
{
    /* A and B are stated not to overlap; restrict-qualified local copies
       let the compiler exploit that without changing the signature. */
    double *restrict a = A;
    double *restrict b = B;

    for (long t = 0; t < tsteps; t++) {
        for (long i = 1; i < n - 1; i++) {
            const double *a_prev = a + (i - 1) * n;
            const double *a_cur  = a + i * n;
            const double *a_next = a + (i + 1) * n;
            double       *b_cur  = b + i * n;
            for (long j = 1; j < n - 1; j++)
                b_cur[j] = 0.2 * (a_cur[j] + a_cur[j - 1] + a_cur[j + 1]
                                  + a_next[j] + a_prev[j]);
        }
        for (long i = 1; i < n - 1; i++) {
            const double *b_prev = b + (i - 1) * n;
            const double *b_cur  = b + i * n;
            const double *b_next = b + (i + 1) * n;
            double       *a_cur  = a + i * n;
            for (long j = 1; j < n - 1; j++)
                a_cur[j] = 0.2 * (b_cur[j] + b_cur[j - 1] + b_cur[j + 1]
                                  + b_next[j] + b_prev[j]);
        }
    }
}
