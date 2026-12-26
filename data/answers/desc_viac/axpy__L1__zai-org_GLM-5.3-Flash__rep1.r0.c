#include <math.h>

void axpy(long n, double a, const double *x, double *y)
{
    const double * restrict xr = x;
    double * restrict yr = y;

    long i = 0;

    /* Main loop: process 4 elements at a time.
       This gives the compiler a better chance to keep loads/stores
       overlapping (pipelined) without any SIMD intrinsics. */
    for (; i + 4 <= n; i += 4) {
        yr[i + 0] = a * xr[i + 0] + yr[i + 0];
        yr[i + 1] = a * xr[i + 1] + yr[i + 1];
        yr[i + 2] = a * xr[i + 2] + yr[i + 2];
        yr[i + 3] = a * xr[i + 3] + yr[i + 3];
    }

    /* Tail: handle the remaining 1-3 elements. */
    for (; i < n; ++i) {
        yr[i] = a * xr[i] + yr[i];
    }
}
