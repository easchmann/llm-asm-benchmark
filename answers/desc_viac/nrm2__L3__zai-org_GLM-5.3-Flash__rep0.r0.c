#include <math.h>

double nrm2(long n, const double *x)
{
    /* Find the maximum absolute value to use as a scaling factor.
       This avoids overflow/underflow when squaring the elements. */
    double max = 0.0;
    for (long i = 0; i < n; i++) {
        double a = fabs(x[i]);
        if (a > max)
            max = a;
    }

    /* All elements are exactly zero. */
    if (max == 0.0)
        return 0.0;

    /* Non-finite maximum (inf or NaN): propagate it directly. */
    if (!isfinite(max))
        return max;

    /* Accumulate squares of the scaled elements; each term is <= 1. */
    double sum = 0.0;
    for (long i = 0; i < n; i++) {
        double t = x[i] / max;
        sum += t * t;
    }

    return max * sqrt(sum);
}
