/*
 * lower_bound
 *
 * For each query key keys[t], compute the smallest index i in [0, n]
 * such that i == n or sorted[i] >= keys[t], where sorted is in
 * non-decreasing order (duplicates allowed).  The result is stored
 * in idx[t].
 *
 * call-id: 075410
 */
void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
{
    for (long t = 0; t < q; ++t) {
        const long key = keys[t];

        /*
         * Branch-free binary search.
         *
         * Invariant: the answer lies in the closed interval
         * [base, base + len], whose right end never exceeds n.
         * Initially this is [0, n]; each step shrinks len until
         * it reaches 1.
         */
        long base = 0;
        long len  = n;

        while (len > 1) {
            const long half  = len >> 1;          /* half >= 1        */
            const long probe = base + half - 1;   /* always in [0,n-1]*/
            /* If sorted[probe] < key, the answer is strictly right
             * of probe, so advance base past it.  Written as a
             * conditional add to stay branch-free. */
            base += (sorted[probe] < key) ? half : 0;
            len  -= half;
        }

        /*
         * Now len == 1 and base <= n - 1 (since base + len <= n),
         * so sorted[base] is a valid read.  The answer is base or
         * base + 1 depending on the last unclassified element.
         */
        idx[t] = base + (sorted[base] < key);
    }
}
