/*
 * dot
 *
 * Returns the dot product  x . y = sum_{i=0}^{n-1} x[i] * y[i]
 * for two vectors of length n (n >= 1).
 *
 * Plain C11; no assembly, no intrinsics, no external headers needed.
 * The accumulation is performed strictly left-to-right:
 *
 *     s = 0;
 *     s = ((s + x[0]*y[0]) + x[1]*y[1]) + ... + x[n-1]*y[n-1]
 *
 * which is the canonical reference behaviour for the sum.
 */

double dot(long n, const double *x, const double *y)
{
    long i;
    double s = 0.0;

    for (i = 0; i < n; ++i) {
        s += x[i] * y[i];
    }

    return s;
}
