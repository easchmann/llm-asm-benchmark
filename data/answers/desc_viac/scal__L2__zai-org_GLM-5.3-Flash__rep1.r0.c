#include <math.h>

void scal(long n, double a, double *x)
{
    for (long i = 0; i < n; ++i) {
        x[i] = a * x[i];
    }
}
