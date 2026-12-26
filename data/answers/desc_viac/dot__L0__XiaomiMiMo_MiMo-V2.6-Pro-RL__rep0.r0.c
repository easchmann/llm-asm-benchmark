/*
 * dot — internal product of two double vectors.
 *
 *   double   dot(long n, const double *x, const double *y);
 *
 * Computes  s = sum_{i=0}^{n-1} x[i] * y[i]  exactly as in
 *
 *     double s = 0.0;
 *     for (long i = 0; i < n; i++)
 *         s += x[i] * y[i];
 *     return s;
 *
 * i.e. strict left-to-right accumulation in double precision, with no
 * reassociation, no lowering to extended precision, and no fused
 * multiply-add introduced at the source level.  Consequently the result
 * is bit-identical to the reference implementation for any n >= 1 and
 * any input values (including infinities and NaNs).
 *
 * Plain C11, no inline assembly, no intrinsics, no library calls.
 */

double dot(long n, const double *x, const double *y)
{
    double s = 0.0;
    long i;

    /* n is a runtime argument, so this is a plain counted loop.
       The accumulation is performed in strictly increasing index
       order to reproduce the reference rounding sequence exactly. */
    for (i = 0; i < n; i++) {
        double xi = x[i];
        double yi = y[i];
        double p = xi * yi;

        s += p;
    }

    return s;
}
