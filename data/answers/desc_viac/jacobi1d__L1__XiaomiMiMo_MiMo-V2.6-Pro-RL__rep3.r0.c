/*
 * jacobi1d — 1D Jacobi-style averaging sweep on two alternating arrays.
 *
 * A and B each hold n elements. Elements 0 and n-1 of both arrays are fixed
 * boundary values and are never written. Everything else (indices 1..n-2) is
 * interior and is updated. A and B do not overlap. n >= 3, tsteps >= 1.
 *
 * Semantics (per timestep):
 *     for i = 1 .. n-2:  B[i] = (A[i-1] + A[i] + A[i+1]) / 3
 *     for i = 1 .. n-2:  A[i] = (B[i-1] + B[i] + B[i+1]) / 3
 *
 * The first loop is completed before the second one starts, so the second
 * loop sees the newly updated interior of B together with the original
 * boundary values B[0] and B[n-1].
 */

void jacobi1d(long tsteps, long n, double *A, double *B)
{
    /* Index range of the interior: 1 .. n-2 (inclusive). */
    const long first = 1;
    const long last  = n - 1;   /* loop runs while i < last, i.e. up to n-2 */

    long t;
    long i;

    for (t = 0; t < tsteps; ++t) {

        /* Phase 1: B <- average of neighbouring A values. */
        for (i = first; i < last; ++i) {
            /* Keep the left-to-right addition order of the specification. */
            B[i] = (A[i - 1] + A[i] + A[i + 1]) / 3.0;
        }

        /* Phase 2: A <- average of neighbouring B values (B just updated). */
        for (i = first; i < last; ++i) {
            A[i] = (B[i - 1] + B[i] + B[i + 1]) / 3.0;
        }
    }
}
