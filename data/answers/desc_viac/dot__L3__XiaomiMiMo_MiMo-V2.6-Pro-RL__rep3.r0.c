/*
 * dot:  dot product of two n-element double vectors
 *
 *   double dot(long n, const double *x, const double *y);
 *
 * Returns  sum_{i=0..n-1} x[i] * y[i] .
 *
 * Plain C11, no inline asm, no intrinsics, no external headers.
 */

double dot(long n, const double *x, const double *y)
{
    /* Independent accumulators break the serial FP dependency chain;
     * each lane accumulates its own elements in the natural order. */
    double s0 = 0.0, s1 = 0.0, s2 = 0.0, s3 = 0.0;
    double s4 = 0.0, s5 = 0.0, s6 = 0.0, s7 = 0.0;
    double tail = 0.0;
    long i = 0;

    /* Main loop: 8 elements per iteration. */
    while (n - i >= 8) {
        s0 += x[i + 0] * y[i + 0];
        s1 += x[i + 1] * y[i + 1];
        s2 += x[i + 2] * y[i + 2];
        s3 += x[i + 3] * y[i + 3];
        s4 += x[i + 4] * y[i + 4];
        s5 += x[i + 5] * y[i + 5];
        s6 += x[i + 6] * y[i + 6];
        s7 += x[i + 7] * y[i + 7];
        i += 8;
    }

    /* 4 elements per iteration. */
    while (n - i >= 4) {
        s0 += x[i + 0] * y[i + 0];
        s1 += x[i + 1] * y[i + 1];
        s2 += x[i + 2] * y[i + 2];
        s3 += x[i + 3] * y[i + 3];
        i += 4;
    }

    /* Scalar tail (n < 4 remainder). */
    while (i < n) {
        tail += x[i] * y[i];
        ++i;
    }

    /* Balanced final reduction. */
    {
        double lo = (s0 + s1) + (s2 + s3);
        double hi = (s4 + s5) + (s6 + s7);
        return (lo + hi) + tail;
    }
}
