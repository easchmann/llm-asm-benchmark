/*
 * scal.c -- x <- a*x  for a double-precision vector x of length n
 *
 * Signature matches: void scal(long n, double a, double *x)
 * x is updated in-place; n >= 1 at the call site.
 */

void scal(long n, double a, double *x)
{
    long i;

    /* Defensive guard: nothing to do for empty/invalid input.
     * The contract guarantees n >= 1 and x != 0, so this never
     * changes behaviour for conforming callers. */
    if (n <= 0 || x == 0)
        return;

    for (i = 0; i < n; ++i)
        x[i] = a * x[i];
}
