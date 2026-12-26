/*
 * axpy - Compute y[i] = a * x[i] + y[i] for i = 0 .. n-1.
 *
 * Preconditions:
 *   - n >= 1
 *   - x and y each point to n contiguous doubles
 *   - x and y do not overlap in memory
 *   - y is both read and written (input and output)
 *
 * Solitary function definition, no includes are required.
 */

void axpy(long n, double a, const double *x, double *y)
{
    /* The problem states that x and y never overlap, so we may tell the
     * compiler so via locally restrict-qualified pointers.  This lets GCC
     * vectorize the loop without emitting a runtime aliasing check.
     * (restrict is a C11 keyword; no header is needed.) */
    const double * restrict px = x;
    double * restrict py = y;
    long i;

    for (i = 0; i < n; ++i) {
        py[i] = a * px[i] + py[i];
    }
}
