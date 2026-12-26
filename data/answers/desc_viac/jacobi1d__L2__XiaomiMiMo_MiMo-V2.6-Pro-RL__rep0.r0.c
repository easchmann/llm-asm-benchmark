/*
 * jacobi1d - two sweeps (B then A) of a 3-point Jacobi stencil per timestep.
 *
 *   for t = 0 .. tsteps-1:
 *      B[i] = (A[i-1] + A[i] + A[i+1]) / 3   for 1 <= i <= n-2
 *      A[i] = (B[i-1] + B[i] + B[i+1]) / 3   for 1 <= i <= n-2
 *
 * The boundary elements 0 and n-1 of both arrays hold fixed values and are
 * never written.  A and B do not overlap.
 */

void jacobi1d(long tsteps, long n, double *A, double *B)
{
    /* Let the compiler know that the two grids never alias. */
    double *restrict a = A;
    double *restrict b = B;

    /* Interior points are 1 .. n-2, so the loop upper bound is n-1. */
    const long last = n - 1;

    for (long t = 0; t < tsteps; ++t) {
        for (long i = 1; i < last; ++i)
            b[i] = (a[i - 1] + a[i] + a[i + 1]) / 3.0;

        for (long i = 1; i < last; ++i)
            a[i] = (b[i - 1] + b[i] + b[i + 1]) / 3.0;
    }
}
