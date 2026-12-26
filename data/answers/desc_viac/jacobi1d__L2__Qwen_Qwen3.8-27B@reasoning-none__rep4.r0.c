void jacobi1d(long tsteps, long n, double *A, double *B)
{
    long i;
    long t;

    for (t = 0; t < tsteps; t++) {
        /* First half step: compute B from A */
        for (i = 1; i <= n - 2; i++) {
            B[i] = (A[i - 1] + A[i] + A[i + 1]) / 3.0;
        }

        /* Second half step: compute A from B */
        for (i = 1; i <= n - 2; i++) {
            A[i] = (B[i - 1] + B[i] + B[i + 1]) / 3.0;
        }
    }
}
