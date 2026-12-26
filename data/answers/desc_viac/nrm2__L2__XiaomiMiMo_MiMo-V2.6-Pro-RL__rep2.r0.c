/* nrm2.c
 *
 * double nrm2(long n, const double *x);
 *
 * Returns the Euclidean norm ||x||_2 = sqrt( sum_i x[i]^2 ).
 *
 * Implemented with the scaled (LAPACK/BLAS reference) recursion so that the
 * accumulation cannot overflow for very large components, and cannot underflow
 * to zero for very small ones.  The running value `ssq` is the sum of squares
 * of components divided by the largest magnitude seen so far, i.e.
 *
 *      scale = max_i |x[i]| ,   ssq = 1 + sum_i (x[i]/scale)^2
 *
 * so that the result is  scale * sqrt(ssq).  All auxiliary quantities stay in
 * [0, 1] except ssq itself, which is at most n.
 */

#include <math.h>

double nrm2(long n, const double *x)
{
    double scale = 0.0;
    double ssq = 1.0;

    for (long i = 0; i < n; ++i) {
        const double xi = x[i];
        double t;

        if (xi == 0.0)
            continue;

        const double a = fabs(xi);

        if (scale < a) {
            /* New maximum: rescale the partial sum of squares. */
            t = scale / a;          /* t < 1 */
            ssq = 1.0 + ssq * t * t;
            scale = a;
        } else {
            /* No change of scale: t <= 1. */
            t = a / scale;
            ssq += t * t;
        }
    }

    return scale * sqrt(ssq);
}
