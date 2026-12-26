#include <math.h>

/*
 * Euclidean norm: ||x||_2 = sqrt(sum_i x[i]^2)
 *
 * Uses the classic scaled sum-of-squares algorithm (as in reference
 * BLAS dnrm2) so that intermediate overflow/underflow is avoided for
 * very large or very small element magnitudes.
 */
double nrm2(long n, const double *x)
{
    double scale = 0.0;
    double ssq   = 1.0;
    long   i;

    if (n < 1) {
        return 0.0;
    }

    for (i = 0; i < n; i++) {
        if (x[i] != 0.0) {
            double ax = fabs(x[i]);
            if (scale < ax) {
                double r = scale / ax;
                ssq   = 1.0 + ssq * r * r;
                scale = ax;
            } else {
                double r = ax / scale;
                ssq += r * r;
            }
        }
    }

    return scale * sqrt(ssq);
}
