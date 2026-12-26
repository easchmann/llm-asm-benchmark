#include <math.h>

/*
 * Euclidean norm of a vector of doubles.
 *
 * Uses the classic scaled sum-of-squares algorithm (as in the
 * reference BLAS dnrm2): rather than summing x[i]*x[i] directly,
 * which can overflow or underflow for very large or very small
 * components, the running maximum magnitude is kept as a scale
 * factor and only ratios (<= 1) are squared and accumulated.
 */
double nrm2(long n, const double *x)
{
    double scale = 0.0; /* largest |x[i]| seen so far */
    double ssq   = 1.0; /* sum of (x[i] / scale)^2      */

    for (long i = 0; i < n; ++i) {
        double ax = fabs(x[i]);
        if (ax != 0.0) {
            if (scale < ax) {
                double r = scale / ax;
                ssq = 1.0 + ssq * r * r;
                scale = ax;
            } else {
                double r = ax / scale;
                ssq += r * r;
            }
        }
    }

    return scale * sqrt(ssq);
}
