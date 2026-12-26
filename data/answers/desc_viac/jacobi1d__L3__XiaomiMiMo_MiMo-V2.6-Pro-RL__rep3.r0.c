/* jacobi1d: two-sweep 1-D Jacobi-style averaging on two arrays. */

void jacobi1d(long tsteps, long n, double *A, double *B)
{
    /* Interior elements are indices 1 .. n-2 inclusive. */
    const long imax = n - 1; /* loop bound: i < imax  <=>  i <= n-2 */

    for (long t = 0; t < tsteps; ++t) {
        /* Sweep 1: every interior B[i] becomes the average of A[i-1],A[i],A[i+1].
           A is read-only during this sweep, so the whole sweep is independent. */
        for (long i = 1; i < imax; ++i) {
            B[i] = (A[i - 1] + A[i] + A[i + 1]) / 3.0;
        }

        /* Sweep 2: every interior A[i] becomes the average of B[i-1],B[i],B[i+1],
           using the already-updated B. */
        for (long i = 1; i < imax; ++i) {
            A[i] = (B[i - 1] + B[i] + B[i + 1]) / 3.0;
        }
    }
}
