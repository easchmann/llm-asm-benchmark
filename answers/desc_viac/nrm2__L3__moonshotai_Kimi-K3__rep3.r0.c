#include <math.h>

double nrm2(long n, const double *x)
{
    /*
     * Euclidean norm via the scaled sum-of-squares algorithm
     * (as used by the reference BLAS dnrm2).  Scaling by the
     * largest magnitude seen so far avoids overflow/underflow
     * that a naive sum(x[i]*x[i]) would suffer from.
     */
    double scale = 0.0;   /* running maximum magnitude          */
    double ssq   = 1.0;   /* running scaled sum of squares      */
    long i;

    for (i = 0; i < n; i++) {
        double axi = fabs(x[i]);

        if (axi != 0.0) {
            if (scale < axi) {
                double r = scale / axi;
                ssq   = 1.0 + ssq * r * r;
                scale = axi;
            } else {
                double r = axi / scale;
                ssq += r * r;
            }
        }
    }

    return scale * sqrt(ssq);
}
