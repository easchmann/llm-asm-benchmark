#include <math.h>

double nrm2(long n, const double *x) {
    double scale = 0.0;
    double ssq = 1.0;
    long i;

    for (i = 0; i < n; ++i) {
        double xi = x[i];
        if (xi != 0.0) {
            double abs_xi = fabs(xi);
            if (scale < abs_xi) {
                ssq = 1.0 + ssq * (scale / abs_xi) * (scale / abs_xi);
                scale = abs_xi;
            } else {
                ssq += (abs_xi / scale) * (abs_xi / scale);
            }
        }
    }
    return scale * sqrt(ssq);
}
