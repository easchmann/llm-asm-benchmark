/*
 * jacobi1d - two-step 1D Jacobi smoothing over `tsteps` time steps.
 *
 * Memory layout
 * -------------
 *   A and B hold n doubles each and are both read and written.
 *   The boundary entries A[0], A[n-1], B[0], B[n-1] are never touched;
 *   only indices 1 .. n-2 are updated.
 *   A and B do not overlap (guaranteed by the caller).  That fact is
 *   promoted to a `restrict` promise on local aliases below, so the
 *   compiler may vectorise the two sweeps while the externally visible
 *   signature stays exactly as specified.
 *
 * Floating point semantics
 * ------------------------
 *   Each interior element is computed as
 *       (x[i-1] + x[i] + x[i+1]) / 3.0
 *   with additions associated left-to-right and a real division by 3.0;
 *   no reassociation or reciprocal-multiplication is introduced, so the
 *   results are bit-identical to the naive reference loop nest.
 */

void jacobi1d(long tsteps, long n, double *A, double *B)
{
    /* Non-overlapping local aliases (the caller guarantees disjointness). */
    double * restrict a = A;
    double * restrict b = B;

    const long last = n - 1;   /* interior loop runs for i = 1 .. last-1 */

    for (long t = 0; t < tsteps; ++t) {
        /* Sweep 1: B[1..last-1] from A. */
        for (long i = 1; i < last; ++i) {
            b[i] = (a[i - 1] + a[i] + a[i + 1]) / 3.0;
        }

        /* Sweep 2: A[1..last-1] from B. */
        for (long i = 1; i < last; ++i) {
            a[i] = (b[i - 1] + b[i] + b[i + 1]) / 3.0;
        }
    }
}
