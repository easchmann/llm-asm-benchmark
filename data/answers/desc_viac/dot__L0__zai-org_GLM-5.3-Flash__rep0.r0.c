#include <math.h>

double dot(long n, const double *x, const double *y)
{
    const double *restrict xr = x;
    const double *restrict yr = y;

    double s0 = 0.0;
    double s1 = 0.0;
    double s2 = 0.0;
    double s3 = 0.0;

    long i = 0;

    /* Main loop: 4 independent accumulators to break the serial
       dependency chain; this also gives the compiler a chance to
       use SIMD on the multiply-add work. */
    for (i = 0; i + 4 <= n; i += 4) {
        s0 += xr[i + 0] * yr[i + 0];
        s1 += xr[i + 1] * yr[i + 1];
        s2 += xr[i + 2] * yr[i + 2];
        s3 += xr[i + 3] * yr[i + 3];
    }

    /* Handle the remaining elements one at a time. */
    for (; i < n; i++) {
        s0 += xr[i] * yr[i];
    }

    return s0 + s1 + s2 + s3;
}
