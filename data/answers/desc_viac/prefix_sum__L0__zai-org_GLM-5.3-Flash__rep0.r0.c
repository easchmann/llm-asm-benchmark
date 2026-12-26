/* Cumulative (inclusive) prefix sum of a[0..n-1] into out[0..n-1].
 *
 * Implemented as a blocked two-phase scheme so that most additions form
 * short, independent dependency chains instead of one long serial chain,
 * while every stored value is exactly the same integer sum as the plain
 * sequential version:
 *
 *   Phase 1: compute the total of each 8-element block (tree reduction),
 *            stashing it temporarily at the block's start in out[].
 *   Phase 2: walk block starts, turning the stashed block totals into the
 *            running base (sum of all elements before the block) and filling
 *            the block by adding that base to the in-block running sum.
 *   The final partial block (< 8 elements) is handled with a simple loop.
 *
 * Plain C11, no libraries required. Works for any n >= 1.
 */
void prefix_sum(long n, const long *a, long *out)
{
    long i;

    /* Phase 1: total of every full 8-element block, stored in out[block]. */
    for (i = 0; i + 8 <= n; i += 8) {
        long t01 = a[i + 0] + a[i + 1];
        long t23 = a[i + 2] + a[i + 3];
        long t45 = a[i + 4] + a[i + 5];
        long t67 = a[i + 6] + a[i + 7];
        out[i] = (t01 + t23) + (t45 + t67);
    }

    /* Total of the final partial block, if any; also stash it at its start. */
    {
        long tail_start = i;
        long tail_sum = 0;
        for (; i < n; i++)
            tail_sum += a[i];
        if (tail_start < n)
            out[tail_start] = tail_sum;
    }

    /* Phase 2+3: running base across blocks, then fill each block. */
    {
        long base = 0;
        for (i = 0; i + 8 <= n; i += 8) {
            long bsum = out[i];      /* total of this block (stashed above) */
            long s = base + a[i + 0];
            out[i + 0] = s;
            s += a[i + 1];
            out[i + 1] = s;
            s += a[i + 2];
            out[i + 2] = s;
            s += a[i + 3];
            out[i + 3] = s;
            s += a[i + 4];
            out[i + 4] = s;
            s += a[i + 5];
            out[i + 5] = s;
            s += a[i + 6];
            out[i + 6] = s;
            s += a[i + 7];
            out[i + 7] = s;
            base += bsum;
        }
        /* Final partial block (possibly empty). */
        for (; i < n; i++) {
            base += a[i];
            out[i] = base;
        }
    }
}
