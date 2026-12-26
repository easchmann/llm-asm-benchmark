#include <math.h>

double nrm2(long n, const double *x)
{
    double maxabs = 0.0;
    double sum = 0.0;
    long i;

    /* Find the largest absolute value to avoid overflow/underflow
       when squaring the elements. */
    for (i = 0; i < n; i++) {
        double a = fabs(x[i]);
        if (a > maxabs)
            maxabs = a;
    }

    if (maxabs == 0.0)
        return 0.0;

    for (i = 0; i < n; i++) {
        double s = x[i] / maxabs;
        sum += s * s;
    }

    return maxabs * sqrt(sum);
}
