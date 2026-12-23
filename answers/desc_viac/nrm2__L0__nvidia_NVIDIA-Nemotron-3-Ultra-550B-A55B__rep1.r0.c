#include <math.h>

double nrm2(long n, const double *x) {
    double s = 0.0;
    for (long i = 0; i < n; ++i) {
        double xi = x[i];
        s += xi * xi;
    }
    return sqrt(s);
}
