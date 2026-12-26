#include <math.h>

double nrm2(long n, const double *x)
{
    double sum = 0.0;

    for (long i = 0; i < n; ++i) {
        sum += x[i] * x[i];
    }

    return sqrt(sum);
}
