/* jacobi1d : two-sweep 1-D Jacobi stencil with fixed boundary elements.
 *
 *   Repeaded tsteps times:
 *     for i = 1 .. n-2 :  B[i] = (A[i-1] + A[i] + A[i+1]) / 3
 *     for i = 1 .. n-2 :  A[i] = (B[i-1] + B[i] + B[i+1]) / 3
 *
 *   Elements 0 and n-1 of both arrays are boundary values and are never
 *   written.  A and B are distinct (non-overlapping) arrays of n doubles;
 *   both are read and written.
 */

void jacobi1d(long tsteps, long n, double *A, double *B)
{
    /* The arrays do not overlap (guaranteed by the specification), so the
     * compiler may assume no aliasing between a and b and vectorise the
     * loops. */
    double * restrict a = A;
    double * restrict b = B;

    long t, i;
    const long ilast = n - 2;   /* last interior index */

    /* The specification guarantees n >= 3 and tsteps >= 1; be defensive. */
    if (n < 3L || tsteps < 1L) {
        return;
    }

    for (t = 0L; t < tsteps; ++t) {

        /* Sweep 1: update the interior of B from A. */
        for (i = 1L; i <= ilast; ++i) {
            b[i] = (a[i - 1] + a[i] + a[i + 1]) / 3.0;
        }

        /* Sweep 2: update the interior of A from the refreshed B. */
        for (i = 1L; i <= ilast; ++i) {
            a[i] = (b[i - 1] + b[i] + b[i + 1]) / 3.0;
        }
    }
}
