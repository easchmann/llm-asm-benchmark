/* scal — in-place vector scaling: x = a * x
 *
 * Signature : void scal(long n, double a, double *x)
 * n  : number of elements in x (at least 1 for valid calls)
 * a  : scalar multiplier, passed by value
 * x  : array of n doubles, read and written in place
 *
 * Plain C11, no includes, no inline assembly, no intrinsics.
 * The loop is written in a form that gcc auto-vectorizes (-O2/-O3)
 * while remaining a straightforward scalar definition.
 */

void scal(long n, double a, double *x)
{
    double *p;
    long i;

    /* Defensive: nothing to do for an empty or invalid length. */
    if (x == 0 || n <= 0)
        return;

    /* Pointer-based traversal keeps the inner loop simple and helps
     * the optimizer expose contiguous, alias-free (local p) accesses. */
    for (i = 0, p = x; i < n; ++i, ++p) {
        *p = a * (*p);
    }
}
