/*
 * jacobi1d - two half-steps of a 1D three-point averaging stencil per timestep.
 *
 *   for (t = 0; t < tsteps; t++) {
 *       B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0;   i = 1 .. n-2
 *       A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0;   i = 1 .. n-2
 *   }
 *
 * A and B each hold n elements, are non-overlapping, and both take part in the
 * computation: elements 0 and n-1 are fixed boundary values that are never
 * written, all interior elements are overwritten in place.
 *
 * The operand order of every addition and the division by 3.0 are kept exactly
 * as specified so the results are bit-identical to the reference loop nest.
 */

/*
 * One half-step: dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0, i = 1 .. n-2.
 *
 * dst and src never overlap (dst only receives interior writes, src is only
 * read), so the restrict qualifiers are legal and let the compiler generate a
 * straight-line vectorized loop without alias checks.
 */
static void jacobi_halfstep(double *restrict dst, const double *restrict src, long n)
{
    long i;
    for (i = 1; i < n - 1; ++i) {
        dst[i] = (src[i - 1] + src[i] + src[i + 1]) / 3.0;
    }
}

void jacobi1d(long tsteps, long n, double *A, double *B)
{
    if (n < 3 || tsteps <= 0) {
        return;
    }

    for (long t = 0; t < tsteps; ++t) {
        jacobi_halfstep(B, A, n);   /* B <- f(A) */
        jacobi_halfstep(A, B, n);   /* A <- f(B) */
    }
}
