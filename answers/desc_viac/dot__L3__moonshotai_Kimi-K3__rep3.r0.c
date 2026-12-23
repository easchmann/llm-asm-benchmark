/*
 * dot.c
 *
 * Computes the dot product of two vectors:
 *
 *     result = sum_{i=0}^{n-1} x[i] * y[i]
 *
 * Plain C11, no SIMD intrinsics, no inline assembly.
 * The compiler is free to auto-vectorize the simple loop below.
 */

double dot(long n, const double *x, const double *y)
{
    double sum = 0.0;

    for (long i = 0; i < n; ++i) {
        sum += x[i] * y[i];
    }

    return sum;
}
