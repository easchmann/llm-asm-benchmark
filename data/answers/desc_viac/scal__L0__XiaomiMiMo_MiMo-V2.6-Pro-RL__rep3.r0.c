/* scal(): multiply each element of the vector x (length n) in place by the
 * scalar a, i.e. x[i] <- a * x[i] for i = 0 .. n-1.
 *
 * Norm: plain C11, no libraries, no inline assembly or intrinsics.
 * The loop bodies are independent element-wise products, so any decent
 * compiled -O2/-O3 run of gcc will auto-vectorize it over double elements.
 */

void scal(long n, double a, double *x)
{
    long i = 0;
    const long m = n;          /* known >= 1, but the loop is written to be general */
    double *xp = x;

    for (; i < m; ++i)
        xp[i] = a * xp[i];
}
