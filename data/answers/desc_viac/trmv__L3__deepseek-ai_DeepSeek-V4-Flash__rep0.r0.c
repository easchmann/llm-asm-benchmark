#include <math.h>

void trmv(long n, const double *L, const double *x, double *y) {
    for (long i = 0; i < n; ++i) {
        double sum = 0.0;
        const double *row = L + i * n;
        for (long j = 0; j <= i; ++j) {
            sum += row[j] * x[j];
        }
        y[i] = sum;
    }
}
