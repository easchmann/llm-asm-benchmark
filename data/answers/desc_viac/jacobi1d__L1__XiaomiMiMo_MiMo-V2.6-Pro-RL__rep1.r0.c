/*
 * jacobi1d - two-sweep 1D Jacobi relaxation.
 *
 * A and B each hold n doubles ("restricted": the buffers never overlap).
 * Elements 0 and n-1 are fixed boundary values and are never written; only
 * the interior 1 .. n-2 is updated, tsteps times, in this order:
 *
 *     B[i] <- (A[i-1] + A[i] + A[i+1]) / 3        for i = 1 .. n-2
 *     A[i] <- (B[i-1] + B[i] + B[i+1]) / 3        for i = 1 .. n-2
 *
 * The two sweeps are kept as separate passes over the full interior so the
 * operations and their evaluation order match the definition exactly.  The
 * restrict-qualified accessors let the compiler emit fully vectorised,
 * alias-check-free code for both passes (the FP results remain bit-identical
 * to a plain scalar evaluation, since all operations are element-wise).
 */

void jacobi1d(long tsteps, long n, double *A, double *B)
{
    /* A and B do not overlap: make that part of the compile-time contract. */
    double * restrict a = A;
    double * restrict b = B;

    const long last = n - 1;   /* exclusive bound: interior is 1 .. n-2 */
    long t, i;

    for (t = 0; t < tsteps; ++t) {

        /* Sweep 1: B <- stencil(A) ; reads only the (still original) A. */
        for (i = 1; i < last; ++i) {
            b[i] = (a[i - 1] + a[i] + a[i + 1]) / 3.0;
        }

        /* Sweep 2: A <- stencil(B) ; reads only the (fully updated) B. */
        for (i = 1; i < last; ++i) {
            a[i] = (b[i - 1] + b[i] + b[i + 1]) / 3.0;
        }
    }
}
