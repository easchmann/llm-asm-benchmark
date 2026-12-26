#include <math.h>

/*
 * Euclidean (2-)norm of a vector: sqrt( sum_{i=0}^{n-1} x[i]^2 ).
 *
 * Uses the classic scaled sum-of-squares algorithm (as in LAPACK's dnrm2):
 * the running maximum magnitude "scale" is maintained so that every
 * accumulated term is (x[i] / scale)^2 <= 1.  This avoids overflow when
 * elements are large and underflow when elements are tiny, while the
 * result is recovered as scale * sqrt(ssq).
 */
double nrm2(long n, const double *x)
{
    double scale = 0.0; /* largest magnitude seen so far */
    double ssq   = 1.0; /* scaled sum of squares          */
    long i;

    if (n < 1 || x == NULL) {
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
                ssq   += r * r;
            }
        }
    }

    return scale * sqrt(ssq);
}
