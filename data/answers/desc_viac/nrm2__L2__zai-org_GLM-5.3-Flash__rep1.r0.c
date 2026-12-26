#include <math.h>

double nrm2(long n, const double *x)
{
    double scale = 0.0;
    long i;

    for (i = 0; i < n; i++) {
        double ax = fabs(x[i]);
        if (ax > scale) {
            scale = ax;
        }
    }

    if (scale == 0.0) {
        return 0.0;
    }

    double sumsq = 0.0;
    for (i = 0; i < n; i++) {
        double t = x[i] / scale;
        sumsq += t * t;
    }

    return scale * sqrt(sumsq);
}
