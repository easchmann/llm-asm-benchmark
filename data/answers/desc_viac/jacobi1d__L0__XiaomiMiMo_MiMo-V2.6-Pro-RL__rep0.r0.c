/*
 * jacobi1d - two half sweeps of a 1D 3-point Jacobi stencil per time step.
 *
 *   for (t = 0; t < tsteps; t++) {
 *       for (i = 1; i < n - 1; i++)
 *           B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0;
 *       for (i = 1; i < n - 1; i++)
 *           A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0;
 *   }
 *
 * A and B each hold n elements (n >= 3).  Elements 0 and n-1 of both arrays
 * are fixed boundary values and are never written here; only indices
 * 1 .. n-2 are updated.  A and B do not overlap (hence `restrict`), and the
 * floating point operation order per element is exactly the one shown above.
 */

void jacobi1d(long tsteps, long n, double * restrict A, double * restrict B)
{
    const long last = n - 1;          /* upper bound is exclusive */

    for (long t = 0; t < tsteps; ++t) {

        /* First half sweep: read A (read-only in this phase), write B. */
        for (long i = 1; i < last; ++i)
            B[i] = (A[i - 1] + A[i] + A[i + 1]) / 3.0;

        /* Second half sweep: read the updated B, write A. */
        for (long i = 1; i < last; ++i)
            A[i] = (B[i - 1] + B[i] + B[i + 1]) / 3.0;
    }
}
