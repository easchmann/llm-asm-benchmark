#include <math.h>

double nrm2(long n, const double *x)
{
    double maxabs = 0.0;
    double sum = 0.0;
    long i;

    /* Find the largest magnitude element to use as a scaling factor.
       This avoids overflow when squaring very large values and
       underflow when squaring very small ones. */
    for (i = 0; i < n; i++) {
        double a = fabs(x[i]);
        if (a > maxabs)
            maxabs = a;
    }

    if (maxabs == 0.0)
        return 0.0;

    /* Scale every element by maxabs, so each scaled value lies in
       [-1, 1] and its square is safe from overflow/underflow. */
    for (i = 0; i < n; i++) {
        double s = x[i] / maxabs;
        sum += s * s;
    }

    return maxabs * sqrt(sum);
}
