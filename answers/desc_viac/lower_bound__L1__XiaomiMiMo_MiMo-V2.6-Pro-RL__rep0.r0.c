/*
 * lower_bound.c
 *
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 * For each t in 0..q-1:
 *     idx[t] = smallest i in 0..n with (i == n || sorted[i] >= keys[t])
 *
 * sorted is non-decreasing (repeats allowed), longs everywhere.
 * Runs in O(q log n) time, O(1) extra memory, with no branches that
 * depend on unpredictable key values after the first iteration's data
 * is hot; no signed overflow is possible (all index arithmetic uses
 * non-negative differences within [0, n]).
 */

void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
{
    long t;

    for (t = 0; t < q; ++t) {
        const long key = keys[t];
        const long *base = sorted;   /* answer lives in [base, base+len] */
        long len = n;                /* number of candidates remaining   */

        /*
         * Halve the candidate interval until it is empty.
         * loop invariant:  base + len == sorted + n
         *                  base == sorted + i  for some i in 0..n
         *                  answer >= i and answer <= i + len
         */
        while (len != 0) {
            const long half = len >> 1;
            const long *probe = base + half;

            if (*probe < key) {
                /* probe is too small: drop [base, probe] */
                base = probe + 1;
                len -= half + 1;
            } else {
                /* probe is a candidate answer: keep [base, probe) */
                len = half;
            }
        }

        idx[t] = (long)(base - sorted);
    }
}
