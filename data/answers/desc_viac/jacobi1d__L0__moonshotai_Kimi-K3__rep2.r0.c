/*
 * jacobi1d - 1D Jacobi iteration.
 *
 * A and B each have n elements; elements 0 and n-1 are fixed boundary
 * values and are never written. A and B do not overlap. n >= 3,
 * tsteps >= 1.
 *
 * Per time step:
 *   B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0   for 1 <= i <= n-2
 *   A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0   for 1 <= i <= n-2
 */

void jacobi1d(long tsteps, long n, double *A, double *B)
{
    /* Restrict-qualified locals: the caller guarantees A and B do not
     * overlap, so the compiler need not emit run-time aliasing checks
     * and can vectorize the loops. */
    double *restrict a = A;
    double *restrict b = B;

    for (long t = 0; t < tsteps; t++) {
        for (long i = 1; i < n - 1; i++)
            b[i] = (a[i - 1] + a[i] + a[i + 1]) / 3.0;
        for (long i = 1; i < n - 1; i++)
            a[i] = (b[i - 1] + b[i] + b[i + 1]) / 3.0;
    }
}
