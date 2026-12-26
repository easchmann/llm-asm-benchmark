/* axpy:  y[i] <- a * x[i] + y[i]  for i in [0, n-1]
 *
 * x and y hold n doubles, do not overlap, and y is read-modify-written.
 * Plain C11, no intrinsics / inline asm. */

void axpy(long n, double a, const double *x, double *y)
{
    long i = 0L;

    /* Process 4 elements per iteration while it is safe to do so;
       n & ~3L is the largest multiple of 4 not exceeding n
       (n is at least 1, but the code also tolerates n <= 0). */
    const long n4 = n & ~3L;

    for (; i < n4; i += 4L) {
        const double x0 = x[i + 0L];
        const double x1 = x[i + 1L];
        const double x2 = x[i + 2L];
        const double x3 = x[i + 3L];

        const double y0 = y[i + 0L];
        const double y1 = y[i + 1L];
        const double y2 = y[i + 2L];
        const double y3 = y[i + 3L];

        y[i + 0L] = a * x0 + y0;
        y[i + 1L] = a * x1 + y1;
        y[i + 2L] = a * x2 + y2;
        y[i + 3L] = a * x3 + y3;
    }

    /* Remaining 0..3 elements. */
    for (; i < n; ++i) {
        y[i] = a * x[i] + y[i];
    }
}
