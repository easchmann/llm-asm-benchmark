#include <math.h>

void axpy(long n, double a, const double *x, double *y) {
    long i;
    for (i = 0; i < n; i++) {
        y[i] = a * x[i] + y[i];
    }
}
