#include <math.h>

/*
 * nrm2 - Euclidean norm (2-norm) of the vector x[0..n-1].
 *
 * The naive computation sqrt(sum x[i]*x[i]) overflows as soon as an element
 * exceeds sqrt(DBL_MAX) and underflows for very small vectors.  To stay
 * accurate for the whole range of representable values we work with a
 * dynamically scaled representation:
 *
 *      ||x|| = scale * sqrt(ssq)
 *
 * where scale is the largest magnitude encountered so far and ssq is the sum
 * of the squares of all elements divided by scale.  Every element is
 * therefore normalised to the interval [0,1] before being squared, so neither
 * the squares nor their sum can overflow or underflow spuriously, while the
 * final multiplication only happens once and is exact enough.
 *
 * Only <math.h> is used (fabs, sqrt, isinf, HUGE_VAL).
 */

double nrm2(long n, const double *x)
{
    double scale = 0.0;   /* largest |x[i]| seen so far            */
    double ssq   = 1.0;   /* sum (x[i]/scale)^2, starts with 1.0     */
    double r;

    if (n <= 0 || x == 0) {
        return 0.0;
    }

    for (long i = 0; i < n; ++i) {
        const double v = x[i];

        if (v == 0.0) {
            continue;             /* skips both +0.0 and -0.0 */
        }

        const double a = fabs(v);

        /* An infinite component makes the whole norm infinite. */
        if (isinf(a)) {
            return HUGE_VAL;
        }

        /*
         * A NaN falls through: the comparisons are false, so we take the
         * "else" branch, r becomes NaN and the whole result becomes NaN,
         * which is the natural behaviour.
         */
        if (a > scale) {
            /* New maximum: rescale the accumulated sum of squares. */
            r = scale / a;
            ssq = 1.0 + ssq * r * r;
            scale = a;
        } else {
            r = a / scale;
            ssq += r * r;
        }
    }

    /* All elements were zero: scale == 0.0 gives a correct result of 0.0. */
    return scale * sqrt(ssq);
}
