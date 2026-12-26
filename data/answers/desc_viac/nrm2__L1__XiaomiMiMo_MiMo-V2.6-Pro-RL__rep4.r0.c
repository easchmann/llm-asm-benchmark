/*
 * nrm2 - Euclidean norm (2-norm) of a vector.
 *
 *   s   = sum_{i=0}^{n-1} x[i] * x[i]
 *   ret = sqrt(s)
 *
 * n >= 1, x points to n doubles.
 */

#include <math.h>

double nrm2(long n, const double *x)
{
    double s = 0.0;
    long i;

    for (i = 0; i < n; ++i) {
        s = s + x[i] * x[i];
    }

    return sqrt(s);
}
