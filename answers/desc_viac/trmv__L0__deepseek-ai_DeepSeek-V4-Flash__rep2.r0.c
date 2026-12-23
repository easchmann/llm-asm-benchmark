#include <math.h>

void trmv(long n, const double *L, const double *x, double *y) {
    for (long i = 0; i < n; i++) {
        double sum = 0.0;
        long base = i * n;
        // Since only j <= i matters, we iterate up to i
        for (long j = 0; j <= i; j++) {
            sum += L[base + j] * x[j];
        }
        y[i] = sum;
    }
}
