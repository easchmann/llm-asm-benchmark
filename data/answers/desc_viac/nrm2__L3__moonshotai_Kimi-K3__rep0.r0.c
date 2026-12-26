#include <math.h>

double nrm2(long n, const double *x)
{
    double scale = 0.0;
    double ssq = 1.0;

    for (long i = 0; i < n; ++i) {
        double v = x[i];

        if (v != 0.0) {
            double a = fabs(v);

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
