/* dot.c
 *
 * Computes the dot product of two vectors of length n:
 *     s = sum_{i=0}^{n-1} x[i] * y[i]
 * evaluated in the exact order given (strictly sequential).
 */

double dot(long n, const double *x, const double *y)
{
    double s = 0.0;
    for (long i = 0; i < n; i++)
        s += x[i] * y[i];
    return s;
}
