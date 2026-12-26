/*
 * scal - in-place scaling of a double vector: x[i] = a * x[i]
 *
 * Signature is fixed; the function must behave exactly like
 *   for (long i = 0; i < n; i++) x[i] = a * x[i];
 * under IEEE-754 double arithmetic (no reassociation, no fast-math
 * shortcuts).  Only the memory referenced by x[0..n-1] is touched, and
 * the operation is performed strictly left to right.
 */

void scal(long n, double a, double *x)
{
    long i;
    long m;

    /* n is guaranteed >= 1 by the specification, but the loop is written
     * so that a non-positive length is simply a no-op. */
    if (n <= 0) {
        return;
    }

    m = n;

    for (i = 0; i < m; i++) {
        x[i] = a * x[i];
    }
}
