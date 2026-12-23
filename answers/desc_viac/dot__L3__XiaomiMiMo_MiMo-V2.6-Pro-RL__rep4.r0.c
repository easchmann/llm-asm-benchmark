/*
 * dot.c
 *
 * dot - sum of the products of corresponding elements of x and y.
 *
 * double dot(long n, const double *x, const double *y);
 *
 * Plain C11, no inline assembly, no SIMD intrinsics.
 */

double dot(long n, const double *x, const double *y)
{
    double s = 0.0;

    /* n >= 1; the loop also degenerates gracefully to 0.0 for n <= 0 */
    for (long i = 0; i < n; ++i) {
        s += x[i] * y[i];
    }

    return s;
}
