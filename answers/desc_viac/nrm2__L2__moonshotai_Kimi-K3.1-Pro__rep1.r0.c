#include <math.h>

double nrm2(long n, const double *x)
{
    double scale = 0.0;
    double sumsq = 1.0;

    for (long i = 0; i < n; ++i) {
        double ax = fabs(x[i]);

        if (isinf(ax)) {
            return ax;
        }

        if (ax != 0.0) {
            if (scale < ax) {
                double ratio = scale / ax;
                sumsq = 1.0 + sumsq * ratio * ratio;
                scale = ax;
            } else {
                double ratio = ax / scale;
                sumsq += ratio * ratio;
            }
        }
    }

    return scale * sqrt(sumsq);
}
