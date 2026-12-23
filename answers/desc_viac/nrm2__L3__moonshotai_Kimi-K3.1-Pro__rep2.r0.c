#include <math.h>

double nrm2(long n, const double *x)
{
    double scale = 0.0;
    double ssq = 1.0;

    /* Accumulate a scaled sum of squares to avoid unnecessary
       overflow and underflow. */
    for (long i = 0; i < n; ++i) {
        double ax = fabs(x[i]);

        if (ax == 0.0)
            continue;

        if (isinf(ax))
            return INFINITY;

        if (scale < ax) {
            double r = scale / ax;
            ssq = 1.0 + ssq * r * r;
            scale = ax;
        } else {
            double r = ax / scale;
            ssq += r * r;
        }
    }

    return scale * sqrt(ssq);
}
