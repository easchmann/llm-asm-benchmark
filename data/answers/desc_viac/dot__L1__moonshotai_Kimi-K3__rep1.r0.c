/* dot.c
 *
 * Computes the dot product of two double-precision vectors:
 *     s = sum_{i=0}^{n-1} x[i] * y[i]
 *
 * Accumulation order is the sequential left-to-right order
 * implied by the specification:
 *     for each i from 0 to n-1:
 *         s <- s + x[i] * y[i]   (s starts at 0)
 *
 * Plain C11, no SIMD intrinsics, no inline assembly.
 */

double dot(long n, const double *x, const double *y)
{
    double s = 0.0;

    for (long i = 0; i < n; i++) {
        s = s + x[i] * y[i];
    }

    return s;
}
