#include <math.h>

void axpy(long n, double a, const double *x, double *y)
{
    const double * restrict xr = x;
    double * restrict yr = y;

    for (long i = 0; i < n; ++i) {
        yr[i] = a * xr[i] + yr[i];
    }
}
