/* jacobi1d — 1D Jacobi stencil (two half-sweeps per time step).
 *
 * A and B hold n elements each; they do not overlap.  Elements 0 and n-1 of
 * both arrays are fixed boundary values and are never written.  Only the
 * interior elements 1 .. n-2 are updated, exactly as specified:
 *
 *   repeat tsteps times:
 *       for i in 1..n-2: B[i] = (A[i-1] + A[i] + A[i+1]) / 3
 *       for i in 1..n-2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3
 *
 * The second half-sweep uses the B values produced by the first half-sweep,
 * so both sweeps run in place with no extra storage: every element read by
 * the second sweep is either a just-written interior element of B or one of
 * the untouched boundary values.
 *
 * The additions are performed in the written order ((A[i-1] + A[i]) + A[i+1])
 * and the result is divided by 3.0 (not multiplied by a reciprocal), which
 * keeps the arithmetic bit-identical to the straightforward formulation.
 */

void jacobi1d(long tsteps, long n, double *A, double *B)
{
    /* Local restrict pointers let the compiler assume the two arrays do not
       overlap (guaranteed by the contract of the function). */
    double * const restrict a = A;
    double * const restrict b = B;

    const long last = n - 1;   /* exclusive bound: valid i are 1 .. n-2 */

    for (long t = 0; t < tsteps; ++t) {

        /* Half-sweep 1: A -> B */
        for (long i = 1; i < last; ++i) {
            b[i] = (a[i - 1] + a[i] + a[i + 1]) / 3.0;
        }

        /* Half-sweep 2: B -> A (reads the B computed above) */
        for (long i = 1; i < last; ++i) {
            a[i] = (b[i - 1] + b[i] + b[i + 1]) / 3.0;
        }
    }
}
