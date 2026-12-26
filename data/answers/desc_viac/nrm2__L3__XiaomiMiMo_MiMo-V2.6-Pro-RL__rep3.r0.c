/* nrm2.c
 *
 * double nrm2(long n, const double *x)
 *
 * Returns the Euclidean (2-)norm of the vector x with n elements, i.e.
 *     sqrt( x[0]^2 + x[1]^2 + ... + x[n-1]^2 )
 *
 * Implementation notes:
 *  - The sum of squares is accumulated in scaled form so that the
 *    computation neither overflows nor underflows for intermediate
 *    values:  |x| == scale * sqrt(ssq)
 *    is maintained at every step, just as in LAPACK's DZNRM2/DLASSQ.
 *  - Special values are handled: NaNs propagate a NaN, infinities give
 *    +inf, an all-zero vector gives 0.
 *  - Plain C11, no intrinsics, no inline assembly.
 */

#include <math.h>

double nrm2(long n, const double *x)
{
    double scale = 0.0;   /* largest magnitude seen so far            */
    double ssq   = 1.0;   /* sum of squares, scaled by 1/scale^2      */
    long i;

    for (i = 0; i < n; i++) {
        const double a = fabs(x[i]);

        /* Propagate non-finite results. */
        if (isnan(a) || isinf(a))
            return a;

        if (a > 0.0) {
            if (a > scale) {
                /* Rescale: ratio of old scale to new scale is < 1. */
                const double t = scale / a;
                ssq = 1.0 + ssq * t * t;
                scale = a;
            } else {
                /* Ratio |x[i]|/scale is <= 1, so t*t cannot overflow. */
                const double t = a / scale;
                ssq += t * t;
            }
        }
    }

    /* scale * sqrt(ssq): correct also for a zero vector (0 * 1 == 0). */
    return scale * sqrt(ssq);
}
