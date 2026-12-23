/*
 * prefix_sum - inclusive prefix sum (scan).
 *
 *   out[i] = a[0] + a[1] + ... + a[i]   for 0 <= i < n
 *
 * Plain C11, x86-64, no external dependencies.  `a` and `out` are disjoint.
 * The addition is performed with the natural wrap-around behaviour of the
 * machine (as any plain `long` accumulation in C would), so no special
 * handling for extreme values is attempted.
 */

void prefix_sum(long n, const long *a, long *out)
{
    long s = 0;          /* running sum: equals out[i] after each store */
    long i = 0;
    long m = n & ~3L;    /* largest multiple of 4 that is <= n */

    /* Four elements per iteration: the four loads are independent and the
     * accumulate chain has one add per element (near optimal for a linear
     * scan), while branch/loop overhead is amortised over four stores. */
    for (; i < m; i += 4) {
        long x0 = a[i];
        long x1 = a[i + 1];
        long x2 = a[i + 2];
        long x3 = a[i + 3];

        s += x0;
        out[i] = s;
        s += x1;
        out[i + 1] = s;
        s += x2;
        out[i + 2] = s;
        s += x3;
        out[i + 3] = s;
    }

    /* Remaining 0..3 elements. */
    for (; i < n; ++i) {
        s += a[i];
        out[i] = s;
    }
}
