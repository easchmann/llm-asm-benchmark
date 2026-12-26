#include <math.h>

double nrm2(long n, const double *x)
{
    double scale = 0.0;
    double ssq = 1.0; /* accumulated sum of squares in scaled units */
    long i;

    /* Use the classic BLAS dnrm2 scaling strategy so that overflow
       does not occur even when elements are near DBL_MAX, and harmful
       underflow is avoided when elements are tiny. */
    for (i = 0; i < n; i++) {
        double xi = fabs(x[i]);
        if (xi > 0.0) {
            if (scale < xi) {
                double r = scale / xi;   /* in (0,1] */
                ssq = 1.0 + ssq * r * r;
                scale = xi;
            } else {
                double r = xi / scale;   /* in (0,1] */
                ssq += r * r;
            }
        }
    }

    return scale * sqrt(ssq);
}
