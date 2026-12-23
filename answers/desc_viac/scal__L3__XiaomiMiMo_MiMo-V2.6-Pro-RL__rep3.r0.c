/*
 * scal: multiply each element of the n-element vector x by the scalar a,
 * in place.  Plain C11, no external dependencies.
 */

void scal(long n, double a, double *x)
{
    long i;

    /* n is guaranteed >= 1 by contract; the guard keeps the loop bounds
       sane for defensively passed values and costs nothing at runtime. */
    if (n <= 0) {
        return;
    }

    for (i = 0; i < n; ++i) {
        x[i] = x[i] * a;
    }
}
