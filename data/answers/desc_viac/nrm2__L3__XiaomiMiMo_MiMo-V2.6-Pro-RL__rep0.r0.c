/*
 * nrm2 - Euclidean (L2) norm of a vector of doubles.
 *
 *      nrm2(n, x) = sqrt( x[0]^2 + x[1]^2 + ... + x[n-1]^2 )
 *
 * Implementation notes
 * --------------------
 *  * The squares are accumulated after the vector has been divided by the
 *    largest magnitude |x|_max occurring in it.  Every scaled element then
 *    lies in [-1, 1], so no intermediate quantity can overflow (even if some
 *    x[i] is close to DBL_MAX) or underflow to a meaningless zero (even if
 *    some x[i] is close to DBL_MIN).  The final unscaling is a single
 *    multiplication by |x|_max * sqrt(...).
 *  * The scaled squares are added with Neumaier compensated summation, which
 *    keeps the round-off of the sum essentially independent of n.
 *  * Special cases: all-zero (or empty) input returns +0.0; an infinite
 *    element yields INFINITY; a NaN element yields NAN.
 */

#include <math.h>

double nrm2(long n, const double *x)
{
    long i;
    double scale, sum, comp, t, v, s;

    /* ---- Pass 1: largest magnitude in the vector ------------------ */
    scale = 0.0;
    for (i = 0; i < n; ++i) {
        t = fabs(x[i]);
        if (t > scale) {
            scale = t;
        }
    }

    if (scale == 0.0) {
        /* All elements are ±0.0 ... unless one of them is a NaN. */
        for (i = 0; i < n; ++i) {
            if (x[i] != x[i]) {
                return NAN;
            }
        }
        return 0.0;
    }
    if (scale == INFINITY) {
        /* At least one element is infinite, so the norm is infinite. */
        return INFINITY;
    }

    /* ---- Pass 2: compensated sum of the scaled squares ------------ */
    sum = 0.0;
    comp = 0.0;
    for (i = 0; i < n; ++i) {
        t = x[i] / scale;   /* |t| <= 1 */
        v = t * t;          /* 0 <= v <= 1 */
        s = sum + v;
        if (sum >= v) {
            comp += (sum - s) + v;
        } else {
            comp += (v - s) + sum;
        }
        sum = s;
    }

    return scale * sqrt(sum + comp);
}
