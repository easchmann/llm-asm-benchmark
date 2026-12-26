void jacobi1d(long tsteps, long n, double *A, double *B)
{
    long i, t;
    for (t = 0; t < tsteps; t++) {
        for (i = 1; i < n - 1; i++) {
            B[i] = 0.5 * (A[i] + 0.5 * (A[i - 1] + A[i + 1]));
        }
        for (i = 1; i < n - 1; i++) {
            A[i] = 0.5 * (B[i] + 0.5 * (B[i - 1] + B[i + 1]));
        }
    }
}
