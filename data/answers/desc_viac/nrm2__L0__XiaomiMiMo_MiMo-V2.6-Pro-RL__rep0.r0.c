#include <math.h>

/*
 * nrm2 - Euclidean (L2) norm of a vector.
 *
 *   s = sum_{i=0}^{n-1} x[i]*x[i],  return sqrt(s)
 *
 * n >= 1, x holds n doubles. Most aggressive optimization is left to the
 * compiler: the loop body consists of independent multiply/adds on a
 * read-only array, so gcc auto-vectorizes it and uses several accumulators.
 */
double nrm2(long n, const double *x)
{
    double s = 0.0;

    for (long i = 0; i < n; ++i) {
        double xi = x[i];
        s += xi * xi;
    }

    return sqrt(s);
}
