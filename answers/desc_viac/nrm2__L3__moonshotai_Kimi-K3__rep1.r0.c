#include <math.h>

double nrm2(long n, const double *x)
{
    /*
     * Compute sqrt(sum x_i^2) using the classic scaled
     * sum-of-squares algorithm (as in BLAS dnrm2):
     * maintain result as scale * sqrt(ssq), updating so that
     * no intermediate value can overflow or underflow.
     */
    double scale = 0.0;
    double ssq = 1.0;
    long i;

    for (i = 0; i < n; i++) {
        double ax = fabs(x[i]);
        if (ax != 0.0) {
            if (scale < ax) {
                double r = scale / ax;
                ssq = 1.0 + ssq * r * r;
                scale = ax;
            } else {
                double r = ax / scale;
                ssq = ssq + r * r;
            }
        }
    }

    return scale * sqrt(ssq);
}
