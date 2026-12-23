#include <math.h>

double nrm2(long n, const double *x) {
    double scale = 0.0;
    double sum = 0.0;

    for (long i = 0; i < n; ++i) {
        double xi = x[i];
        if (xi != 0.0) {
            double abs_xi = fabs(xi);
            if (scale < abs_xi) {
                double ratio = scale / abs_xi;
                sum = sum * ratio * ratio + 1.0;
                scale = abs_xi;
            } else {
                double ratio = abs_xi / scale;
                sum += ratio * ratio;
            }
        }
    }
    return scale * sqrt(sum);
}
