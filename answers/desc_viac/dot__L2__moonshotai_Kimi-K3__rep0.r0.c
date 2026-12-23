/*
 * dot.c -- dot product of two double-precision vectors.
 *
 * double dot(long n, const double *x, const double *y)
 *
 * Returns sum_{i=0}^{n-1} x[i] * y[i].
 * Plain C11, no inline assembly, no SIMD intrinsics.
 */

double dot(long n, const double *x, const double *y)
{
    double sum = 0.0;

    for (long i = 0; i < n; i++) {
        sum += x[i] * y[i];
    }

    return sum;
}
