/* jacobi1d: 1-D Jacobi stencil on two ping-ponging arrays (PolyBench-style).
 *
 * Per time step:
 *   1) interior of B  <-  (A[i-1] + A[i] + A[i+1]) / 3
 *   2) interior of A  <-  (B[i-1] + B[i] + B[i+1]) / 3
 *
 * Elements 0 and n-1 of both A and B are boundary values and are never touched.
 * n >= 3, tsteps >= 1, A and B have n elements and do not overlap.
 */

void jacobi1d(long tsteps, long n, double *A, double *B)
{
    /* A and B are known not to overlap; copied into restrict-qualified
       locals so the two sweeps can be vectorised without alias checks. */
    double * restrict a = A;
    double * restrict b = B;

    const double oneThird = 1.0 / 3.0;
    const long last = n - 1;   /* index of the right boundary */

    long t;
    long i;

    for (t = 0; t < tsteps; ++t) {

        /* Sweep 1: interior of B from A. */
        for (i = 1; i < last; ++i) {
            b[i] = (a[i - 1] + a[i] + a[i + 1]) * oneThird;
        }

        /* Sweep 2: interior of A from B. */
        for (i = 1; i < last; ++i) {
            a[i] = (b[i - 1] + b[i] + b[i + 1]) * oneThird;
        }
    }
}
