#include <math.h>

double nrm2(long n, const double *x)
{
    double scale = 0.0;
    double ssq = 1.0;
    long i;

    /* Scaled sum-of-squares algorithm (as in reference BLAS dnrm2):
       avoids overflow/underflow that a naive sum of squares would
       suffer for very large or very small elements. */
    for (i = 0; i < n; ++i) {
        double ax = fabs(x[i]);
        if (ax != 0.0) {
            if (scale < ax) {
                double r = scale / ax;
                ssq = 1.0 + ssq * r * r;
                scale = ax;
            } else {
                double r = ax / scale;
                ssq += r * r;
            }
        }
    }

    return scale * sqrt(ssq);
}
