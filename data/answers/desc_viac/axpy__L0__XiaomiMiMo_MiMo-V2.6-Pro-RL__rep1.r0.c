/*
 * axpy — y := a*x + y
 *
 *     void axpy(long n, double a, const double *x, double *y);
 *
 * x and y each hold n elements, they never overlap, and n >= 1.
 * y is read and written; x is read only.
 *
 * The restricted local pointers below state the documented non-overlap
 * contract to the compiler (plain C11 `restrict`), which lets it generate a
 * straight-line, fully vectorizable loop without runtime alias checks.
 */

void axpy(long n, double a, const double *x, double *y)
{
    const double *restrict xp = x;
    double *restrict yp = y;

    long i = 0L;
    const long n4 = n & ~3L;      /* largest multiple of 4 that is <= n */

    /* Main loop: four independent chains per iteration. */
    for (; i < n4; i += 4L) {
        const double x0 = xp[i], x1 = xp[i + 1], x2 = xp[i + 2], x3 = xp[i + 3];
        const double y0 = yp[i], y1 = yp[i + 1], y2 = yp[i + 2], y3 = yp[i + 3];

        yp[i]     = a * x0 + y0;
        yp[i + 1] = a * x1 + y1;
        yp[i + 2] = a * x2 + y2;
        yp[i + 3] = a * x3 + y3;
    }

    /* Remaining 0..3 elements. */
    for (; i < n; ++i)
        yp[i] = a * xp[i] + yp[i];
}
