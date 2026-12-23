#include <stddef.h>

void axpy(long n, double a, const double *x, double *y)
{
    /* Local restrict-qualified copies tell the compiler that x and y do
       not alias (guaranteed by the caller), which enables plain loads,
       stores, and FMA-based vectorization by the auto-vectorizer without
       any intrinsics or inline assembly. */
    const double * restrict xr = x;
    double * restrict yr = y;

    for (long i = 0; i < n; ++i) {
        yr[i] = a * xr[i] + yr[i];
    }
}
