/* dot: sum of elementwise products of two double vectors.
 *
 *   s = 0.0;
 *   for (i = 0; i < n; ++i) s += x[i] * y[i];
 *   return s;
 *
 * Floating-point additions are performed strictly in index order, so the
 * result matches the reference algorithm bit for bit (assuming default
 * rounding and no NaNs/Infs at play on the same terms).
 */

double dot(long n, const double *restrict x, const double *restrict y)
{
    double s = 0.0;

    for (long i = 0; i < n; ++i) {
        s += x[i] * y[i];
    }

    return s;
}
