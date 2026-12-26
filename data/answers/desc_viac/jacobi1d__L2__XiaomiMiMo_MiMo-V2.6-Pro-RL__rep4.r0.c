/*
 * jacobi1d - tsteps iterations of a 3-point Jacobi stencil.
 *
 * Each timestep consists of two half-steps:
 *
 *   B[i] = (A[i-1] + A[i] + A[i+1]) / 3    for 1 <= i <= n-2
 *   A[i] = (B[i-1] + B[i] + B[i+1]) / 3    for 1 <= i <= n-2
 *
 * The half-steps are applied in that order: all of B is computed from the
 * current A before any element of A is overwritten, so no extra storage is
 * required.  Elements 0 and n-1 of both arrays are boundary values: they are
 * only read, never written.  A and B do not overlap.
 */

void jacobi1d(long tsteps, long n, double *A, double *B)
{
    long t, i;
    long last = n - 1;   /* index of the trailing boundary element */

    for (t = 0; t < tsteps; ++t) {

        /* First half-step: B_i = (A_{i-1} + A_i + A_{i+1}) / 3 */
        for (i = 1; i < last; ++i) {
            B[i] = (A[i - 1] + A[i] + A[i + 1]) / 3.0;
        }

        /* Second half-step: A_i = (B_{i-1} + B_i + B_{i+1}) / 3 */
        for (i = 1; i < last; ++i) {
            A[i] = (B[i - 1] + B[i] + B[i + 1]) / 3.0;
        }
    }
}
