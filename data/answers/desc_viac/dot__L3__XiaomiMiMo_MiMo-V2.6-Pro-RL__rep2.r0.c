/*
 * dot(n, x, y)
 *
 * Computes the dot product of two length-n double-precision vectors:
 *
 *     result = sum_{i=0}^{n-1} x[i] * y[i]
 *
 * Accumulation is performed left to right in a single accumulator, so the
 * rounding order is the canonical one for this expression.
 */

double dot(long n, const double *x, const double *y)
{
    double s = 0.0;
    long i;

    /* Process 4 elements per iteration; the terms are still added in their
     * natural left-to-right order, so results are identical to a plain loop. */
    for (i = 0; i + 4 <= n; i += 4) {
        double p0 = x[i + 0] * y[i + 0];
        double p1 = x[i + 1] * y[i + 1];
        double p2 = x[i + 2] * y[i + 2];
        double p3 = x[i + 3] * y[i + 3];

        s += p0;
        s += p1;
        s += p2;
        s += p3;
    }

    for (; i < n; ++i) {
        s += x[i] * y[i];
    }

    return s;
}
