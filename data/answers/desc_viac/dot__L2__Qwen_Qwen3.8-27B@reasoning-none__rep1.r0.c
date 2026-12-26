#include <math.h>

double dot(long n, const double *x, const double *y) {
    double result = 0.0;
    for (long i = 0; i < n; i++) {
        result += x[i] * y[i];
    }
    return result;
}
