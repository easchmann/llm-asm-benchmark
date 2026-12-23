#include <math.h>

double dot(long n, const double *x, const double *y)
{
    double s = 0.0;
    long i = 0;

    /* Main loop with 4-way partial sums to expose
       instruction-level parallelism to the compiler. */
    double s0 = 0.0, s1 = 0.0, s2 = 0.0, s3 = 0.0;
    long m = n & ~(long)3;

    for (; i < m; i += 4) {
        s0 += x[i + 0] * y[i + 0];
        s1 += x[i + 1] * y[i + 1];
        s2 += x[i + 2] * y[i + 2];
        s3 += x[i + 3] * y[i + 3];
    }

    s = (s0 + s1) + (s2 + s3);

    /* Tail for the remaining elements. */
    for (; i < n; i++)
        s += x[i] * y[i];

    return s;
}
