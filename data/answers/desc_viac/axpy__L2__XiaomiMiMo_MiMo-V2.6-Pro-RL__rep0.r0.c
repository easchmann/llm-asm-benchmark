/* axpy: y = a*x + y
 *
 * n      : number of elements (>= 1)
 * a      : scalar
 * x, y   : arrays of n doubles, non-overlapping; y is input and output
 *
 * Plain C11, no privileged headers, no intrinsics or inline assembly.
 */

void axpy(long n, double a, const double *x, double *y)
{
    /* x and y are known not to overlap, so tell the compiler. */
    const double * restrict xp = x;
    double * restrict yp = y;
    long i = 0;

    /* Main loop, 4-way unrolled: the compiler can vectorize the four
     * independent accumulation streams while keeping the per-element
     * evaluation order exactly (a*x[i]) + y[i]. */
    for (; i + 3 < n; i += 4) {
        double x0 = xp[i + 0];
        double x1 = xp[i + 1];
        double x2 = xp[i + 2];
        double x3 = xp[i + 3];

        double y0 = yp[i + 0];
        double y1 = yp[i + 1];
        double y2 = yp[i + 2];
        double y3 = yp[i + 3];

        yp[i + 0] = a * x0 + y0;
        yp[i + 1] = a * x1 + y1;
        yp[i + 2] = a * x2 + y2;
        yp[i + 3] = a * x3 + y3;
    }

    /* Tail: remaining 0..3 elements. */
    for (; i < n; ++i) {
        yp[i] = a * xp[i] + yp[i];
    }
}
