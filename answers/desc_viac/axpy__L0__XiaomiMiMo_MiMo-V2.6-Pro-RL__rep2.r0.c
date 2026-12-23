/*
 * axpy: y = a*x + y, elementwise for n doubles.
 *
 * x and y are non-overlapping arrays of n doubles; y is both input and
 * output.  The per-element expression a*x[i] + y[i] keeps the same
 * rounding order as the scalar reference loop, so the compiler may
 * vectorize it without assuming any associativity, while the
 * non-overlap guarantee keeps such vectorization valid.
 */

void axpy(long n, double a, const double *x, double *y)
{
    long i;

    /* n is stated to be at least 1; the loop is also a correct
       no-op when n <= 0. */
    for (i = 0; i < n; ++i) {
        y[i] = a * x[i] + y[i];
    }
}
