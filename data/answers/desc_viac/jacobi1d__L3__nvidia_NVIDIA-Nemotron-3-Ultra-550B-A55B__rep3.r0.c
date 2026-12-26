void jacobi1d(long tsteps, long n, double *A, double *B)
{
    for (long t = 0; t < tsteps; ++t) {
        /* Update interior of B using current A */
        for (long i = 1; i < n - 1; ++i) {
            B[i] = (A[i - 1] + A[i] + A[i + 1]) / 3.0;
        }
        /* Update interior of A using new B */
        for (long i = 1; i < n - 1; ++i) {
            A[i] = (B[i - 1] + B[i] + B[i + 1]) / 3.0;
        }
    }
}
