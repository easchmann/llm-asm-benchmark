#include <math.h>

void trmv(long n, const double *L, const double *x, double *y) {
    for (long i = 0; i < n; ++i) {
        double sum = 0.0;
        // Only iterate j from 0 to i (inclusive) because L is lower triangular.
        for (long j = 0; j <= i; ++j) {
            sum += L[i * n + j] * x[j];
        }
        y[i] = sum;
    }
}
