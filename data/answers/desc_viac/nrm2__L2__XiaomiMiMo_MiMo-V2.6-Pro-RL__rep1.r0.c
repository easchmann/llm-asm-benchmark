#include <math.h>

/*
 * nrm2 - Euclidean (L2) norm of a vector.
 *
 *     ||x||_2 = sqrt( x[0]^2 + x[1]^2 + ... + x[n-1]^2 )
 *
 * The sum of squares is accumulated with the classic scaled sum-of-squares
 * scheme (Blue's algorithm, essentially the algorithm used by LAPACK's
 * dnrm2).  Instead of forming the potentially overflowing/underflowing
 * squares x[i]*x[i], the running maximum magnitude `scale` is tracked and
 * the partial sums are accumulated as ratios in [0,1].  The final result is
 * formed as scale * sqrt(ssq), so the computation is stable for vectors
 * whose elements range from subnormal to near DBL_MAX.
 *
 * The returned value is exact to within a few ulps of the true norm.
 *
 * Build with plain C11 (link with -lm for math.h's sqrt/fabs).
 */

double nrm2(long n, const double *x)
{
    double scale = 0.0;   /* running maximum of |x[i]|                       */
    double ssq   = 1.0;   /* scaled sum of squares, starts at 1.0 (fictive)  */
    long   i;

    /* Defensive: empty vector has norm 0. */
    if (n <= 0) {
        return 0.0;
    }

    for (i = 0; i < n; ++i) {
        double v = x[i];

        /* Skip exact zeros (also covers -0.0), nothing to accumulate. */
        if (v != 0.0) {
            double a = fabs(v);

            if (scale < a) {
                /* New maximum: rescale the accumulated sum of squares. */
                double r = scale / a;      /* r < 1 */
                ssq   = 1.0 + ssq * r * r;
                scale = a;
            } else {
                /* scale > 0 here, and r <= 1, so r*r cannot overflow. */
                double r = a / scale;
                ssq += r * r;
            }
        }
    }

    /* All elements were zero remains scale == 0 -> returns 0.0. */
    return scale * sqrt(ssq);
}
