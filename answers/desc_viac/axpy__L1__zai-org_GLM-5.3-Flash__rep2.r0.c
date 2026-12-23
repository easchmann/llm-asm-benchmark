#include <math.h>

void axpy(long n, double a, const double *x, double *y)
{
    const double * restrict rx = x;
    double * restrict ry = y;

    long i;
    for (i = 0; i < n; ++i) {
        ry[i] = a * rx[i] + ry[i];
    }
}
