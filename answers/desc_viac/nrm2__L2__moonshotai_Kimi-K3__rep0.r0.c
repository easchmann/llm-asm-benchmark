#include <math.h>

double nrm2(long n, const double *x)
{
    /*
     * Compute the Euclidean norm using the standard scaled sum-of-squares
     * algorithm (as in the reference BLAS dnrm2).  This avoids overflow
     * when components are large and underflow when they are tiny.
     */
    double scale = 0.0;  /* running maximum magnitude */
    double ssq   = 1.0;  /* scaled sum of squares     */
    long i;

    for (i = 0; i < n; i++) {
        double v = x[i];
        if (v != 0.0) {
            double av = fabs(v);
            if (scale < av) {
                double r = scale / av;
                ssq   = 1.0 + ssq * r * r;
                scale = av;
            } else {
                double r = av / scale;
                ssq += r * r;
            }
        }
    }

    return scale * sqrt(ssq);
}
