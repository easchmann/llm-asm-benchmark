#include <math.h>

void axpy(long n, double a, const double *x, double *y)
{
    /* gcc  cannot know for sure that x and y do not overlap,
       so local restrict-qualified copies let the compiler
       vectorize the loop safely (e.g. with SSE/AVD at -O2/-O3). */
    const double *restrict rx = x;
    double *restrict ry = y;

    for (long i = 0; i < n; i++)
        ry[i] = a * rx[i] + ry[i];
}
