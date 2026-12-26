/*
 * jacobi1d: two complementary 1-D Jacobi sweeps per time step.
 *
 *   for t in [0, tsteps):
 *       B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0   for i = 1 .. n-2
 *       A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0   for i = 1 .. n-2
 *
 * Elements 0 and n-1 of both arrays are fixed boundary values and are
 * never touched here.  A and B never overlap, which is communicated to
 * the compiler through the local "restrict" aliases below so that both
 * sweeps can be vectorised and kept independent.
 *
 * No standard library headers are required.
 */

void jacobi1d(long tsteps, long n, double *A, double *B)
{
    long t, i;

    /* Restricted local aliases: the compiler may assume a and b never
       overlap, although the parameters themselves keep their plain type. */
    double * restrict a = A;
    double * restrict b = B;

    if (n < 3 || tsteps < 1)
        return;

    const long last = n - 1;   /* first element past the updated region */

    for (t = 0; t < tsteps; ++t) {

        /* Sweep 1: read A, write B.  Every i is independent, so the loop
           is a plain data-parallel stencil over contiguous memory. */
        for (i = 1; i < last; ++i)
            b[i] = (a[i - 1] + a[i] + a[i + 1]) / 3.0;

        /* Sweep 2: read B (fully updated above), write A. */
        for (i = 1; i < last; ++i)
            a[i] = (b[i - 1] + b[i] + b[i + 1]) / 3.0;
    }
}
