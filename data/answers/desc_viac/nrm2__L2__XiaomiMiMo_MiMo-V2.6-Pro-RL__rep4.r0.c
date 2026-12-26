#include <math.h>

/*
 * double nrm2(long n, const double *x)
 *
 * Returns the Euclidean norm  ||x||_2 = sqrt(sum_{i=0}^{n-1} x[i]^2).
 *
 * The sum of squares is accumulated with a moving scale factor (as in the
 * BLAS xNRM2 kernels) so that neither overflow nor underflow occurs in the
 * intermediate squares for any finite input range.  The final rescaling is
 * done with frexp/scalbn so the multiplication itself cannot overflow
 * prematurely either.
 */
double nrm2(long n, const double *x)
{
    double scale = 0.0;   /* largest |x[i]| seen so far                    */
    double ssq   = 1.0;   /* carries  sum_i x[i]^2  =  scale^2 * ssq        */
    long i;

    for (i = 0; i < n; ++i) {
        double v = x[i];

        /* NaN in the input => NaN result; +-Inf => +Inf result. */
        if (isnan(v))
            return v;
        if (isinf(v))
            return HUGE_VAL;

        {
            double a = fabs(v);
            if (a != 0.0) {
                if (scale < a) {
                    double t = scale / a;   /* t <= 1, no overflow */
                    ssq = 1.0 + ssq * t * t;
                    scale = a;
                } else {
                    double t = a / scale;   /* t <= 1, no overflow */
                    ssq += t * t;
                }
            }
        }
    }

    if (scale == 0.0)
        return 0.0;

    {
        int e;
        double f = frexp(scale, &e);   /* scale = f * 2^e, 0.5 <= f < 1 */
        /* norm = scale * sqrt(ssq) = (f * sqrt(ssq)) * 2^e */
        return scalbn(f * sqrt(ssq), e);
    }
}
