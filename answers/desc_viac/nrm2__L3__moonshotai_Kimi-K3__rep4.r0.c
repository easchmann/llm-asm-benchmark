/*
 * nrm2 -- Euclidean norm of a double-precision vector.
 *
 * Computes sqrt( sum_i x[i]^2 ) using the classic scaled
 * sum-of-squares algorithm (as in the reference BLAS dnrm2),
 * which avoids overflow for very large elements and underflow
 * for very small elements.
 */

#include <math.h>

double nrm2(long n, const double *x)
{
    double scale = 0.0; /* maximum |x[i]| seen so far        */
    double ssq   = 1.0; /* scaled sum of squares             */

    for (long i = 0; i < n; ++i) {
        double xi = x[i];
        if (xi != 0.0) {
            double ax = fabs(xi);
            if (scale < ax) {
                double r = scale / ax;
                ssq   = 1.0 + ssq * r * r;
                scale = ax;
            } else {
                double r = ax / scale;
                ssq += r * r;
            }
        }
    }

    return scale * sqrt(ssq);
}
