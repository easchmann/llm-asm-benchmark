/*
 * axpy - Computes y[i] = a * x[i] + y[i] for i = 0 .. n-1.
 *
 * Preconditions: n >= 1; x and y each hold n doubles; x and y do not
 * overlap (x is read-only, y is read and written).
 */

void axpy(long n, double a, const double *x, double *y)
{
    /* The caller guarantees that x and y never overlap.  Re-stating that
     * fact with restrict (together with the ivdep pragma below) tells the
     * compiler that the two streams are independent, so the loop can be
     * vectorised and fully unrolled at compile time.  The pointers are
     * used only through px/py afterwards, so the restrict contract holds.
     */
    const double * restrict px = x;
    double * restrict py = y;

#pragma GCC ivdep
    for (long i = 0; i < n; ++i) {
        py[i] = a * px[i] + py[i];
    }
}
