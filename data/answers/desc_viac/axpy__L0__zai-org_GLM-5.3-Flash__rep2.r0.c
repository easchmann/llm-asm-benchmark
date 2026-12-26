#include <math.h>

void axpy(long n, double a, const double *x, double *y)
{
    /* The caller guarantees that x and y do not overlap, so we can
       safely use restrict-qualified local copies. This allows gcc to
       auto-vectorize the loop without worrying about aliasing. */
    const double *restrict xr = x;
    double *restrict yr = y;

    #pragma GCC optimize("O3")
    for (long i = 0; i < n; i++) {
        yr[i] = a * xr[i] + yr[i];
    }
}
