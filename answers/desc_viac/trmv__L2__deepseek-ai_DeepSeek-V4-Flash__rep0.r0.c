#include <math.h>

void trmv(long n, const double *L, const double *x, double *y) {
    for (long i = 0; i < n; i++) {
        double sum = 0.0;
        // Multiply row i of L (lower triangular part) by x
        for (long j = 0; j <= i; j++) {
            sum += L[i*n + j] * x[j];
        }
        y[i] = sum;
    }
}
