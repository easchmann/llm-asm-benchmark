#include <stddef.h>

void scal(long n, double a, double *x)
{
    double * restrict px = x;
    for (long i = 0; i < n; i++) {
        px[i] = a * px[i];
    }
}
