/*
 * jacobi1d - 1-D Jacobi stencil with double buffering.
 *
 * Repeated tsteps times:
 *
 *     for i = 1 .. n-2 :  B[i] <- (A[i-1] + A[i] + A[i+1]) / 3
 *     for i = 1 .. n-2 :  A[i] <- (B[i-1] + B[i] + B[i+1]) / 3
 *
 * Elements 0 and n-1 of both arrays hold fixed boundary values and are never
 * written.  Each sweep only reads from one array and writes to the other,
 * while the caller guarantees that the two arrays never overlap, so the two
 * sweeps can simply be run back to back in time.
 */

void jacobi1d(long tsteps, long n, double *A, double *B)
{
    /* A and B provably do not overlap (caller contract); ghc/gcc's alias
     * analysis is much happier with that knowledge, which is what lets the
     * two stencil sweeps be auto-vectorised. */
    double *restrict a = A;
    double *restrict b = B;

    if (tsteps <= 0 || n < 3)
        return;

    const long last = n - 1;          /* loop runs i = 1 .. n-2 */

    for (long t = 0; t < tsteps; ++t) {

        /* Sweep 1: B <- running average of the A triples.
         * Interior update only: A[0], A[n-1], B[0], B[n-1] stay untouched. */
        for (long i = 1; i < last; ++i) {
            b[i] = (a[i - 1] + a[i] + a[i + 1]) / 3.0;
        }

        /* Sweep 2: A <- running average of the B triples (the array B is now
         * fully up to date, including its fixed end points). */
        for (long i = 1; i < last; ++i) {
            a[i] = (b[i - 1] + b[i] + b[i + 1]) / 3.0;
        }
    }
}
