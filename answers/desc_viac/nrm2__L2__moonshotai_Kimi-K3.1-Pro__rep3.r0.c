#include <math.h>

double nrm2(long n, const double *x)
{
    double scale = 0.0;
    double ssq = 1.0;

    /* Accumulate a scaled sum of squares to avoid unnecessary
       overflow and underflow when squaring the elements. */
    for (long i = 0; i < n; ++i) {
        double ax = fabs(x[i]);

        if (isinf(ax)) {
            return ax;
        }

        if (ax != 0.0) {
            if (scale < ax) {
                double ratio = scale / ax;
                ssq = 1.0 + ssq * ratio * ratio;
                scale = ax;
            } else {
                double ratio = ax / scale;
                ssq += ratio * ratio;
            }
        }
    }

    return scale * sqrt(ssq);
}
