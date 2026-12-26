/* prefix_sum.c
 *
 * Inclusive prefix sums over n 64-bit signed integers:
 *
 *     out[i] = a[0] + a[1] + ... + a[i]     for 0 <= i < n
 *
 * a and out are disjoint, out is write-only, n >= 1 (values of n <= 0
 * are handled safely as a no-op).  The computation is a strict serial
 * recurrence -- each element depends on the previous running total --
 * so a single pass with a local accumulator is the natural, correct
 * implementation for any runtime n.  No headers are needed.
 */

void prefix_sum(long n, const long *a, long *out)
{
    long s = 0;

    for (long i = 0; i < n; ++i) {
        s += a[i];
        out[i] = s;
    }
}
