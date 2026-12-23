/* lower_bound: for each query key, find the first index i in [0, n]
 * such that i == n or sorted[i] >= key.
 *
 * Plain C11, no standard-library dependencies, no extra memory.
 * Per query: classic binary search collapsing the search window
 * [base, base+len) -- at every step half of the remaining window is
 * discarded, so the loop runs at most floor(log2(n)) + 1 times.
 * All index arithmetic stays within [0, n] and cannot overflow
 * because base + len <= n is preserved as an invariant.
 */

void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
{
    long t;

    for (t = 0; t < q; ++t) {
        const long key = keys[t];
        long base = 0;
        long len = n;

        /* Invariant: the answer lies in [base, base + len]. */
        while (len > 0) {
            const long half = len >> 1;
            const long mid = base + half;
            const long v = sorted[mid];

            if (v < key) {
                /* sorted[mid] is still < key: everything up to and
                 * including mid can be discarded. */
                base = mid + 1;
                len = len - half - 1;
            } else {
                /* sorted[mid] >= key: the answer is at or before mid. */
                len = half;
            }
        }

        idx[t] = base;
    }
}
