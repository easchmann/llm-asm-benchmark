/* jacobi1d: 1-D Jacobi-style stencil sweeping two arrays in turn.
 *
 * For each of tsteps iterations:
 *   B[i] = (A[i-1] + A[i] + A[i+1]) / 3      for i = 1 .. n-2
 *   A[i] = (B[i-1] + B[i] + B[i+1]) / 3      for i = 1 .. n-2   (uses the
 *                                                     just-updated B)
 *
 * Elements 0 and n-1 of both arrays are fixed boundary values and are never
 * written.  A and B do not overlap.
 */

void jacobi1d(long tsteps, long n, double *A, double *B)
{
    if (n < 3 || tsteps < 1)
        return;

    for (long t = 0; t < tsteps; ++t) {
        /* Update the interior of B from the current state of A. */
        for (long i = 1; i < n - 1; ++i) {
            double sum = A[i - 1] + A[i] + A[i + 1];
            B[i] = sum / 3.0;
        }

        /* Update the interior of A from the just-updated state of B. */
        for (long i = 1; i < n - 1; ++i) {
            double sum = B[i - 1] + B[i] + B[i + 1];
            A[i] = sum / 3.0;
        }
    }
}
