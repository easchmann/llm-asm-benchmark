void jacobi1d(long tsteps, long n, double *A, double *B)
{
    long step, i;

    for (step = 0; step < tsteps; step++) {
        /* B[i] = average of A[i-1], A[i], A[i+1] for interior i */
        for (i = 1; i < n - 1; i++) {
            B[i] = (A[i - 1] + A[i] + A[i + 1]) / 3.0;
        }
        /* A[i] = average of B[i-1], B[i], B[i+1] for interior i */
        for (i = 1; i < n - 1; i++) {
            A[i] = (B[i - 1] + B[i] + B[i + 1]) / 3.0;
        }
    }
}
