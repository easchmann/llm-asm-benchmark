#include <math.h>

/*
 * nrm2: return the Euclidean norm (length) of the vector x[0..n-1],
 *       i.e. sqrt( sum_i x[i]^2 ).
 *
 * The computation uses the classic single-pass, scaled accumulation
 * algorithm (the one behind BLAS's dnrm2): the running maximum magnitude
 * is kept in `scale` and the sum of squared ratios in `ssq`.  All
 * intermediate ratios lie in [0, 1], so no intermediate overflow or
 * underflow occurs even when individual elements are near the extremes
 * of the double range, and the accuracy stays close to the true value.
 */

double nrm2(long n, const double *x)
{
    double scale = 0.0;   /* running max |x[i]| seen so far       */
    double ssq   = 1.0;   /* 1 + sum of (|x[i]| / scale)^2        */

    for (long i = 0; i < n; ++i) {
        double a = x[i];

        if (a == 0.0) {
            continue;
        }

        if (a < 0.0) {
            a = -a;
        }

        if (scale < a) {
            double r = scale / a;          /* r <= 1 */
            ssq   = 1.0 + ssq * (r * r);
            scale = a;
        } else {
            double r = a / scale;          /* r <= 1 */
            ssq   += r * r;
        }
    }

    /* If every element was zero, scale == 0 and the result is 0. */
    return scale * sqrt(ssq);
}
