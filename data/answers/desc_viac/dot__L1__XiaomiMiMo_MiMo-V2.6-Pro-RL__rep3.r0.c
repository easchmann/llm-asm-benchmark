/* dot.c — sequential dot product of two length-n vectors.
 *
 * Computes  s = 0 ;  for i = 0 .. n-1:  s += x[i] * y[i] ;  return s
 * exactly in that order, so the floating-point result matches the
 * specified left-to-right accumulation.
 */

double dot(long n, const double *x, const double *y)
{
    double s = 0.0;
    long i;

    for (i = 0; i < n; ++i) {
        s += x[i] * y[i];
    }

    return s;
}
