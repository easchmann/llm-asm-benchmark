/* call-id: 608997 */

#include <math.h>

/*
 * Euclidean norm ||x||_2 = sqrt(sum_i x[i]^2) for a vector of length n.
 *
 * The sum of squares is accumulated in scaled form (the strategy used by the
 * BLAS/LAPACK routine DLASSQ) so that the computation neither overflows nor
 * underflows, and so that the result keeps its accuracy even for vectors whose
 * entries span a huge dynamic range.  At every update at least one of the two
 * operands is 1 or <= 1, hence no intermediate quantity can overflow; the
 * per-element quantities t*t lie in [0, 1].
 */

double nrm2(long n, const double *x)
{
    double scale = 0.0;   /* running maximum of |x[i]|     */
    double ssq   = 1.0;   /* scaled sum of squares          */
    long i;

    for (i = 0; i < n; i++) {
        double v = x[i];

        if (v != 0.0) {
            double a = fabs(v);

            if (scale < a) {          /* new largest magnitude */
                double t = scale / a; /* t in [0, 1)          */
                ssq   = 1.0 + ssq * t * t;
                scale = a;
            } else {                  /* a <= scale           */
                double t = a / scale; /* t in (0, 1]          */
                ssq += t * t;
            }
        }
    }

    /* All-zero vector (or n <= 0) leaves scale == 0, giving 0.0. */
    return scale * sqrt(ssq);
}
