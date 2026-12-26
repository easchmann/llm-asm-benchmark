#include <math.h>

void trmv(long n, const double *L, const double *x, double *y)
{
    for (long i = 0; i < n; i++) {
        /* y[i] = sum over j <= i of L(i,j) * x[j]; upper entries ignored */
        double s = 0.0;
        const double *row = L + (size_t)i * n;
        for (long j = 0; j <= i; j++) {
            s += row[j] * x[j];
        }
        y[i] = s;
    }
}
