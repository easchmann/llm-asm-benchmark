#include <math.h>

/*
 * nrm2 - Euclidean norm of a vector of doubles.
 *
 * Computes s = sum_{i=0}^{n-1} x[i]*x[i] (accumulated in ascending index
 * order, strictly left to right) and returns sqrt(s).
 *
 * Memory layout: x points to n contiguous doubles, n >= 1.
 */
double nrm2(long n, const double *x)
{
    double s = 0.0;
    long i;

    for (i = 0; i < n; ++i) {
        double xi = x[i];
        s += xi * xi;
    }

    return sqrt(s);
}
