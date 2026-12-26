#include <math.h>

double nrm2(long n, const double *x)
{
    double scale = 0.0;
    double ssq = 1.0;

    for (long i = 0; i < n; ++i) {
        double xi = x[i];
        if (xi != 0.0) {
            double absxi = fabs(xi);
            if (scale < absxi) {
                double ratio = scale / absxi;
                ssq = 1.0 + ssq * (ratio * ratio);
                scale = absxi;
            } else {
                double ratio = absxi / scale;
                ssq += ratio * ratio;
            }
        }
    }

    return scale * sqrt(ssq);
}
