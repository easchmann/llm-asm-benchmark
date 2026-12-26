#include <math.h>

/*
 * nrm2 : Euclidean norm (2-norm) of the vector x[0 .. n-1].
 *
 * Implementation notes
 * --------------------
 * The straight-forward formula sqrt(sum x[i]^2) overflows for vectors whose
 * elements are merely moderately large and underflows for tiny elements.
 * Instead we use the classical "scale and sum-of-squares" technique (the same
 * idea as LAPACK's DNRM2):
 *
 *      ||x|| = scale * sqrt(ssq),      ssq = sum (|x[i]|/scale)^2
 *
 * where scale is the largest magnitude encountered.  All quotients |x[i]|/scale
 * lie in (0, 1], so no square can overflow or underflow, and the final result is
 * formed only once.  The initial ssq = 1.0 is the neutral element: on the first
 * non-zero element the factor (scale/ax)^2 is 0, so ssq ends up being exactly the
 * desired scaled sum of squares.  If every element is zero, scale stays 0 and the
 * result 0 * sqrt(1) = 0 is returned.
 *
 * Special values: a NaN anywhere yields a NaN result; an infinity yields an
 * infinity (unless the result would legitimately be a NaN, e.g. when a NaN
 * dominates).
 */

double nrm2(long n, const double *x)
{
    double scale = 0.0;   /* largest |x[i]| seen so far        */
    double ssq   = 1.0;   /* sum of (|x[i]|/scale)^2           */
    long   i;

    for (i = 0; i < n; ++i) {
        double ax = fabs(x[i]);

        if (ax != 0.0) {
            if (scale < ax) {
                /* new maximum: rescale the running sum (r = old_scale/ax <= 1) */
                double r = scale / ax;
                ssq = 1.0 + ssq * r * r;
                scale = ax;
            } else {
                /* ax <= scale (scale > 0 here), r = ax/scale <= 1 */
                double r = (ax == scale) ? 1.0 : ax / scale;
                ssq += r * r;
            }
        }
    }

    return scale * sqrt(ssq);
}
