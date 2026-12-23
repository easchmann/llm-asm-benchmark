void jacobi2d(long tsteps, long n, double *A, double *B)
{
    for (long t = 0; t < tsteps; t++) {
        /* Update B from A */
        for (long i = 1; i < n - 1; i++) {
            long i_n = i * n;
            long ip1_n = (i + 1) * n;
            long im1_n = (i - 1) * n;
            for (long j = 1; j < n - 1; j++) {
                double sum = A[i_n + j] + A[i_n + j - 1] + A[i_n + j + 1]
                           + A[ip1_n + j] + A[im1_n + j];
                B[i_n + j] = 0.2 * sum;
            }
        }
        /* Update A from B */
        for (long i = 1; i < n - 1; i++) {
            long i_n = i * n;
            long ip1_n = (i + 1) * n;
            long im1_n = (i - 1) * n;
            for (long j = 1; j < n - 1; j++) {
                double sum = B[i_n + j] + B[i_n + j - 1] + B[i_n + j + 1]
                           + B[ip1_n + j] + B[im1_n + j];
                A[i_n + j] = 0.2 * sum;
            }
        }
    }
}
