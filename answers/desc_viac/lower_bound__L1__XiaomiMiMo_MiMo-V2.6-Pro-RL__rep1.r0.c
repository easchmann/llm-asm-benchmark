/*
 * lower_bound:
 *   for each query t, idx[t] = smallest i in [0, n] with
 *   i == n or sorted[i] >= keys[t].
 *
 * Implementation: branchless binary search per query.
 * Invariant: the answer lies in [base, base + len).
 */

void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
{
    const long * const restrict s   = sorted;
    const long * const restrict k   = keys;
    long *       const restrict out = idx;

    for (long t = 0; t < q; ++t) {
        const long key = k[t];

        long base = 0;
        long len  = n;

        while (len > 0) {
            const long half  = len >> 1;
            const long probe = base + half;

            /* right == 1 if the whole prefix [base, probe] is < key
               (sorted is non-decreasing), else 0. */
            const long right = s[probe] < key;

            /* right: new range  [probe + 1, base + len)
               else:  new range  [base,        probe    )            */
            base += right * (half + 1);
            len   = right * (len - half - 1) + (1 - right) * half;
        }

        out[t] = base;
    }
}
