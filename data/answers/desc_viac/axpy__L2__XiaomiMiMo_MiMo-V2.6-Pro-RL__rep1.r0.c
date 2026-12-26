/*
 * axpy.c
 *
 * C implementation of the BLAS daxpy operation
 *
 *     y[i] <- a * x[i] + y[i],   i = 0 .. n-1
 *
 * Notes:
 *   - x and y are guaranteed not to overlap (per the specification), so the
 *     pointers are copied into local `restrict`-qualified objects.  This is
 *     ordinary C11 and lets the compiler drop alias checks and emit a fully
 *     vectorised loop (with a single pass, no runtime versioning).
 *   - The expression is written so that the compiler is free to contract
 *     the multiply-add into a fused multiply-add (default -ffp-contract=fast).
 *   - No alignment of x or y is assumed; the loop therefore works for any
 *     pointer values and lengths, and the compiler emits unaligned accesses.
 */

void axpy(long n, double a, const double *x, double *y)
{
    const double * restrict xr = x;
    double * restrict yr = y;
    long i;

    for (i = 0; i < n; ++i) {
        yr[i] = a * xr[i] + yr[i];
    }
}
