#include <math.h>

double nrm2(long n, const double *x) {
    double scale = 0.0;
    double sum_sq = 1.0; /* Using 1.0 to handle scale=0 case */

    for (long i = 0; i < n; ++i) {
        double xi = x[i];
        if (xi != 0.0) {
            double abs_xi = fabs(xi);
            if (scale < abs_xi) {
                /* New maximum absolute value found, rescale existing sum */
                double ratio = scale / abs_xi;
                sum_sq = sum_sq * ratio * ratio + 1.0;
                scale = abs_xi;
            } else {
                /* Current element is not larger than scale, add its squared ratio */
                double ratio = abs_xi / scale;
                sum_sq += ratio * ratio;
            }
        }
    }

    return scale * sqrt(sum_sq);
}
