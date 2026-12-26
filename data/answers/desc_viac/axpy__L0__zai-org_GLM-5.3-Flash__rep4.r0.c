/* call-id: 885824 */

/*
 * y[i] = a * x[i] + y[i]
 *
 * The loop below is written so that GCC can auto-vectorize it efficiently:
 *  - __restrict establishes that x and y do not overlap (as guaranteed),
 *    letting the compiler know loads and stores are independent.
 *  - The loop body uses a simple, straight-line pattern with no conditionals
 *    or aliasing writes, so it vectorizes cleanly into packed
 *    multiply/add instructions on x86-64.
 *
 * A small optimization pragma is applied so that vectorization is enabled
 * even if the file is compiled at a level where GCC would not turn it on by
 * default; at higher optimization levels it is harmless (it is already on).
 */
#pragma GCC optimize ("tree-vectorize")

void axpy(long n, double a, const double *x, double *y)
{
    /* Local restrict-qualified copies of the pointers. */
    double * restrict yr = y;
    const double * restrict xr = x;

    long i;

    for (i = 0; i < n; i++) {
        yr[i] = a * xr[i] + yr[i];
    }
}
