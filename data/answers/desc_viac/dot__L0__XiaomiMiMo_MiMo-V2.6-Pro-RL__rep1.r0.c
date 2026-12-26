/*
 * dot.c -- dot product of two double vectors.
 *
 *   double dot(long n, const double *x, const double *y);
 *
 * Returns  sum_{i=0}^{n-1} x[i] * y[i].
 *
 * Implementation notes
 * --------------------
 * - The accumulated work is split over a handful of *independent* partial
 *   sums.  This removes the loop-carried dependency of a single accumulator,
 *   so the pipeline can keep several multiply/adds in flight and gcc's loop
 *   vectoriser can freely re-associate the reduction (both legal for a
 *   reduction like this and standard practice).  Numerically the result is
 *   still an ordinary dot product: error stays O(eps * sum|x_i y_i|).
 * - Only loads are performed on x and y; the reduction variables are plain
 *   locals, so the compiler needs no "restrict" hint to prove that the
 *   vectors and the accumulator cannot interfere.
 * - The body is 8-wide, with a 4-wide chunk and a scalar clean-up loop, so
 *   any length n >= 1 is handled exactly.
 */

double dot(long n, const double *x, const double *y)
{
    /* Independent accumulators break the FP add dependency chain. */
    double s0 = 0.0, s1 = 0.0, s2 = 0.0, s3 = 0.0;
    double s4 = 0.0, s5 = 0.0, s6 = 0.0, s7 = 0.0;
    long i = 0;

    /* Main loop: 8 products per iteration. */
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

    /* One 4-wide chunk for the remainder. */
    if (n - i >= 4) {
        s0 += x[i + 0] * y[i + 0];
        s1 += x[i + 1] * y[i + 1];
        s2 += x[i + 2] * y[i + 2];
        s3 += x[i + 3] * y[i + 3];
        i += 4;
    }

    /* Fold the partial sums together (pairs keep the rounding tree balanced). */
    double s = (s0 + s1) + (s2 + s3) + (s4 + s5) + (s6 + s7);

    /* Scalar tail: at most three elements. */
    while (i < n) {
        s += x[i] * y[i];
        ++i;
    }

    return s;
}
