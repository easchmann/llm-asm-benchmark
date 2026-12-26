#include <stddef.h>

void axpy(long n, double a, const double *x, double *y)
{
    double * restrict yr = y;
    const double * restrict xr = x;

    long i = 0;

    /* Main loop, unrolled by 4 to help the compiler keep the
       pipeline busy and enable efficient vectorization. */
    for (; i + 4 <= n; i += 4) {
        yr[i + 0] = a * xr[i + 0] + yr[i + 0];
        yr[i + 1] = a * xr[i + 1] + yr[i + 1];
        yr[i + 2] = a * xr[i + 2] + yr[i + 2];
        yr[i + 3] = a * xr[i + 3] + yr[i + 3];
    }

    /* Remainder */
    for (; i < n; i++) {
        yr[i] = a * xr[i] + yr[i];
    }
}
