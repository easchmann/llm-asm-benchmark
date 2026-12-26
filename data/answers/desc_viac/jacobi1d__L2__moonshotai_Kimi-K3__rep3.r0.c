void jacobi1d(long tsteps, long n, double *A, double *B)
{
    const double third = 1.0 / 3.0;

    for (long t = 0; t < tsteps; t++) {
        for (long i = 1; i <= n - 2; i++) {
            B[i] = (A[i - 1] + A[i] + A[i + 1]) * third;
        }
        for (long i = 1; i <= n - 2; i++) {
            A[i] = (B[i - 1] + B[i] + B[i + 1]) * third;
        }
    }
}
