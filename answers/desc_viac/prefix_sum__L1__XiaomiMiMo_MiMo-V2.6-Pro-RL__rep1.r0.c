/*
 * prefix_sum - inclusive prefix sum over 64-bit signed longs.
 *
 *   s = 0
 *   for i = 0 .. n-1:
 *       s = s + a[i]
 *       out[i] = s
 *
 * a and out point to n disjoint elements; out is written-only.
 * The loop is one tight dependency chain of adds, one load and one store
 * per element, which is optimal for x86-64 (1 add/cycle chain, balanced
 * against load/store throughput).  No includes are required.
 */

void prefix_sum(long n, const long *a, long *out)
{
    long s = 0;
    long i = 0;

    for (; i < n; ++i) {
        s += a[i];
        out[i] = s;
    }
}
