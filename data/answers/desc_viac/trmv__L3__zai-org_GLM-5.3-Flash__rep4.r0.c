#include <stddef.h>

void trmv(long n, const double *L, const double *x, double *y)
{
    long i, j;
    const double *row = L;

    for (i = 0; i < n; i++, row += n) {
        double s = 0.0;
        for (j = 0; j <= i; j++) {
            s += row[j] * x[j];
        }
        y[i] = s;
    }
}
