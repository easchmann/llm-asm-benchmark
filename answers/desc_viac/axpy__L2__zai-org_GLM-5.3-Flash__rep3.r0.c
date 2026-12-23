/* axpy.c: y = a*x + y  for vectors of length n */
#include <math.h>

void axpy(long n, double a, const double *x, double *y)
{
    for (long i = 0; i < n; ++i) {
        y[i] += a * x[i];
    }
}
