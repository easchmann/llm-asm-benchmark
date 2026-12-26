/*
 * dot.c
 *
 * double dot(long n, const double *x, const double *y)
 *
 * Computes the dot product sum_{i=0}^{n-1} x[i] * y[i].
 *
 * Plain C11, no inline assembly, no SIMD intrinsics.
 */

double dot(long n, const double *x, const double *y)
{
    double sum = 0.0;
    long i;

    for (i = 0; i < n; i++) {
        sum += x[i] * y[i];
    }

    return sum;
}
