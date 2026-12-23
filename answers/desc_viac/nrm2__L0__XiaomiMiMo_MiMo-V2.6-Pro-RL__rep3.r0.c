#include <math.h>

/*
 * nrm2 - Euclidean norm sqrt(sum_i x[i]*x[i]) of the n-vector x.
 *
 * x holds n doubles, n >= 1.  The accumulation is performed exactly as
 * specified:
 *
 *     double s = 0.0;
 *     for (i = 0; i < n; i++) s += x[i] * x[i];
 *     return sqrt(s);
 *
 * i.e. the squares of the elements are added in increasing index order
 * into a single zero-initialised accumulator, and the square root of that
 * sum is returned.
 */
double nrm2(long n, const double *x)
{
    double s = 0.0;

    for (long i = 0; i < n; i++)
        s += x[i] * x[i];

    return sqrt(s);
}
