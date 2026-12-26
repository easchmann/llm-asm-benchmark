/* Multiply every element of x by a, in place. */
#include <stddef.h>

void scal(long n, double a, double *x)
{
    for (long i = 0; i < n; ++i) {
        x[i] *= a;
    }
}
