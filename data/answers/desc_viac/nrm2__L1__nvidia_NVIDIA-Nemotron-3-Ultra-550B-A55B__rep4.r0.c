#include <math.h>

double nrm2(long n, const double *x) {
    double scale = 0.0;
    double ssq = 1.0;

    for (long i = 0; i < n; ++i) {
        double xi = x[i];
        if (xi != 0.0) {
            double absxi = fabs(xi);
            if (scale < absxi) {
                ssq = 1.0 + ssq * (scale / absxi) * (scale / absxi);
                scale = absxi;
            } else {
                ssq += (absxi / scale) * (absxi / scale);
            }
        }
    }

    return scale * sqrt(ssq);
}
