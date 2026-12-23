#include <math.h>

/*
 * nrm2 - Euclidean (L2) norm of the vector x[0..n-1].
 *
 *   ||x||_2 = sqrt( sum_i x[i]^2 )
 *
 * The sum of squares is accumulated in the scaled form used by the
 * reference BLAS `dnrm2`, so that neither intermediate squaring nor the
 * final result overflows / underflows for representable input data:
 * at every step the largest magnitude seen so far is kept in `scale` and
 * `ssq = 1 + sum_{i: processed} (|x[i]| / scale)^2`, giving
 * |x[i]|^2 through the mathematically exact scalar factor `scale^2`.
 *
 * Special values: a NaN component yields NaN (propagated), and any
 * infinite component yields +INFINITY, which is the true norm of such a
 * vector (avoiding the indeterminate inf/inf that a naive scaled loop
 * would produce).
 */

double nrm2(long n, const double *x)
{
    double scale = 0.0;
    double ssq = 1.0;

    for (long i = 0; i < n; ++i) {
        double a = x[i];

        /* absolute value; also correct for -0.0 */
        if (a < 0.0)
            a = -a;

        if (a == 0.0)
            continue;

        /* handle non-finite components explicitly */
        if (isnan(a))
            return a;            /* NaN propagates */
        if (isinf(a))
            return INFINITY;     /* ||x|| = inf if any component is infinite */

        if (scale < a) {
            double r = scale / a;
            ssq = 1.0 + ssq * r * r;
            scale = a;
        } else {
            double r = a / scale;
            ssq += r * r;
        }
    }

    return scale * sqrt(ssq);
}
