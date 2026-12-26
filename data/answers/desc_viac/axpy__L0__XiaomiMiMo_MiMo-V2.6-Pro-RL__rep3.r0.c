/*
 * axpy:  y[i] = a * x[i] + y[i]   for i = 0 .. n-1
 *
 * Contract: n >= 1; x and y hold n doubles each; x and y do not overlap;
 *           y is read and written.
 */

void axpy(long n, double a, const double *x, double *y)
{
    /* The specification guarantees that x and y do not overlap, so we may
     * declare these local pointers 'restrict'.  This removes the potential
     * aliasing between the loads from x and the stores to y and allows GCC
     * to vectorize the loop while being free to reorder iterations. */
    const double * restrict px = x;
    double * restrict py = y;

    for (long i = 0; i < n; ++i)
        py[i] = a * px[i] + py[i];
}
