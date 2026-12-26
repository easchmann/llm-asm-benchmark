/*
 * scal - multiply each element of the vector x by the scalar a, in place.
 *
 *   x : pointer to n doubles (input/output)
 *   n : number of elements (at least 1 per contract)
 *   a : scaling factor
 *
 * Computation:  x[i] = a * x[i]   for i = 0 .. n-1
 *
 * Each element is updated independently, so the result is bit-identical to
 * a single IEEE-754 double multiplication per element, regardless of n,
 * the value of a (including 0.0, denormals, infinities, NaN, -0.0) and
 * regardless of the alignment of x.
 */

void scal(long n, double a, double *x)
{
    double *x_end;
    long i;

    /* Defensive: the contract guarantees n >= 1 and a valid x, but a cheap
       guard makes the routine safe for the empty/degenerate case too. */
    if (x == (double *)0) {
        return;
    }
    if (n <= 0) {
        return;
    }

    /* Use a plain index loop: straightforward for the optimiser to
       vectorise with -ffast-math / -O3 while remaining exact otherwise. */
    x_end = x + n;
    for (i = 0; i < n; ++i) {
        x[i] = a * x[i];
    }

    (void)x_end; /* keep the bound around without changing semantics */
}
