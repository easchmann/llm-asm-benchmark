#include <math.h>

double dot(long n, const double *x, const double *y)
{
    double s0 = 0.0;
    double s1 = 0.0;
    double s2 = 0.0;
    double s3 = 0.0;

    long i = 0;

    /* Main loop: process 4 elements per iteration with 4 independent
       accumulators to expose instruction-level parallelism. */
    for (; i + 4 <= n; i += 4) {
        s0 += x[i + 0] * y[i + 0];
        s1 += x[i + 1] * y[i + 1];
        s2 += x[i + 2] * y[i + 2];
        s3 += x[i + 3] * y[i + 3];
    }

    /* Tail: handle remaining 1-3 elements. */
    for (; i < n; i++) {
        s0 += x[i] * y[i];
    }

    return s0 + s1 + s2 + s3;
}
