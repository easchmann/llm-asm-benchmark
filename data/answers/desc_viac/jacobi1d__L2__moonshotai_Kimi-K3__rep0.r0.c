/* jacobi1d: tsteps iterations of a 3-point Jacobi stencil.
 *
 * Each time step:
 *   B[i] = (A[i-1] + A[i] + A[i+1]) / 3   for 1 <= i <= n-2
 *   A[i] = (B[i-1] + B[i] + B[i+1]) / 3   for 1 <= i <= n-2
 *
 * Elements 0 and n-1 of both arrays are fixed boundary values and
 * are never written.  A and B are assumed not to overlap.
 */

void jacobi1d(long tsteps, long n, double *A, double *B)
{
    /* The caller guarantees A and B do not overlap; restrict-qualified
       locals let the compiler take advantage of that. */
    double *restrict a = A;
    double *restrict b = B;

    for (long t = 0; t < tsteps; t++) {
        for (long i = 1; i < n - 1; i++)
            b[i] = (a[i - 1] + a[i] + a[i + 1]) / 3.0;

        for (long i = 1; i < n - 1; i++)
            a[i] = (b[i - 1] + b[i] + b[i + 1]) / 3.0;
    }
}
