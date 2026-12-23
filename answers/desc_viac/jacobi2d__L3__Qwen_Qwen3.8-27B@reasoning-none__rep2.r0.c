void jacobi2d(long tsteps, long n, double *A, double *B)
{
    long i, j, t;
    long idx;

    for (t = 0; t < tsteps; t++) {
        /* Update interior of B from A */
        for (i = 1; i <= n - 2; i++) {
            for (j = 1; j <= n - 2; j++) {
                idx = i * n + j;
                B[idx] = 0.2 * (A[idx] +
                                A[idx - 1] +
                                A[idx + 1] +
                                A[idx - n] +
                                A[idx + n]);
            }
        }

        /* Update interior of A from B */
        for (i = 1; i <= n - 2; i++) {
            for (j = 1; j <= n - 2; j++) {
                idx = i * n + j;
                A[idx] = 0.2 * (B[idx] +
                                B[idx - 1] +
                                B[idx + 1] +
                                B[idx - n] +
                                B[idx + n]);
            }
        }
    }
}
