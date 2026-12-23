#include <math.h>

void trmv(long n, const double *L, const double *x, double *y)
{
    for (long i = 0; i < n; i++) {
        const double *row = L + (long)i * n;
        double acc = 0.0;
        for (long j = 0; j <= i; j++) {
            acc += row[j] * x[j];
        }
        y[i] = acc;
    }
}
