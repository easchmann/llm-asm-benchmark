/* Dot product: s = sum_{i=0}^{n-1} x[i] * y[i]                          */
/*                                                                      */
/* Plain C11, no intrinsics, no inline assembly.  Written so that gcc   */
/* can vectorize the reduction loop when relaxation of FP ordering is   */
/* permitted, and to have good ILP in the scalar case otherwise         */
/* (4 independent accumulators break the serial dependency chain).      */

#if defined(__GNUC__)
#define OPTIMALIZE __attribute__((optimize("O3", "Ofast")))
#else
#define OPTIMALIZE
#endif

OPTIMALIZE
double dot(long n, const double *x, const double *y)
{
    /* restrict-qualified local copies tell the compiler the arrays do
       not overlap, without changing the externally visible signature. */
    const double * restrict px = x;
    const double * restrict py = y;

    double s0 = 0.0, s1 = 0.0, s2 = 0.0, s3 = 0.0;
    long i = 0;

    /* Main loop, unrolled x4 with independent partial sums. */
    for (; i + 4 <= n; i += 4) {
        s0 += px[i + 0] * py[i + 0];
        s1 += px[i + 1] * py[i + 1];
        s2 += px[i + 2] * py[i + 2];
        s3 += px[i + 3] * py[i + 3];
    }

    /* Scalar tail (0..3 elements). */
    for (; i < n; i++) {
        s0 += px[i] * py[i];
    }

    return (s0 + s1) + (s2 + s3);
}
