/*
 * jacobi1d — 3-point Jacobi stencil, two half-steps per time step.
 *
 *   B_i = (A_{i-1} + A_i + A_{i+1}) / 3   for 1 <= i <= n-2
 *   A_i = (B_{i-1} + B_i + B_{i+1}) / 3   for 1 <= i <= n-2
 *
 * Elements 0 and n-1 of both arrays are fixed boundary values and are never
 * written.  A and B do not overlap.  n >= 3, tsteps >= 1.
 *
 * Plain C11, no external dependencies.
 */

void jacobi1d(long tsteps, long n, double *A, double *B)
{
    /* The caller guarantees that A and B never overlap, so the
     * restrict qualifiers let the compiler treat the two streams as
     * independent (e.g. for vectorisation of the inner loops). */
    double *restrict a = A;
    double *restrict b = B;

    /* One past the last interior index: the loops run for i = 1 .. n-2. */
    const long end = n - 1;

    long t;
    long i;

    for (t = 0; t < tsteps; ++t) {

        /* --- sweep 1: B <- stencil(A) ------------------------------- */
        for (i = 1; i < end; ++i) {
            b[i] = (a[i - 1] + a[i] + a[i + 1]) / 3.0;
        }

        /* --- sweep 2: A <- stencil(B) ------------------------------- */
        for (i = 1; i < end; ++i) {
            a[i] = (b[i - 1] + b[i] + b[i + 1]) / 3.0;
        }
    }
}
