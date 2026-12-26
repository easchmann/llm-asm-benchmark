#include <math.h>

double nrm2(long n, const double *x)
{
    double scale = 0.0;
    double ssq = 1.0;

    /* Scaled sum of squares avoids unnecessary overflow and underflow. */
    for (long i = 0; i < n; ++i) {
        double a = fabs(x[i]);

        if (isnan(a) || isinf(a))
            return a;

        if (a != 0.0) {
            if (scale < a) {
                double r = scale / a;
                ssq = 1.0 + ssq * r * r;
                scale = a;
            } else {
                double r = a / scale;
                ssq += r * r;
            }
        }
    }

    return scale * sqrt(ssq);
}
