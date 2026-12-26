#include <math.h>

double nrm2(long n, const double *x)
{
    double max = 0.0;
    long i;

    /* First pass: find the largest magnitude element to use as a scale
       factor, which guards against overflow/underflow in the squares. */
    for (i = 0; i < n; i++) {
        double ax = fabs(x[i]);
        if (ax > max)
            max = ax;
    }

    if (max == 0.0)
        return 0.0;  /* covers all-zero vector and n where all entries are 0 */

    /* Second pass: accumulate scaled squares. Each term x[i]/max is at
       most 1 in magnitude, so sum <= n and no overflow occurs. */
    {
        double sum = 0.0;
        for (i = 0; i < n; i++) {
            double t = x[i] / max;
            sum += t * t;
        }
        return max * sqrt(sum);
    }
}
