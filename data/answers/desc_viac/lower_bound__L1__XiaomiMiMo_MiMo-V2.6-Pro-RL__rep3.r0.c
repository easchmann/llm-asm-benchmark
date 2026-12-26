/* lower_bound:
 * for each t in 0..q-1: idx[t] = smallest i in 0..n with i == n or sorted[i] >= keys[t].
 * sorted[0..n-1] is non-decreasing (duplicates allowed).
 * sorted / keys are read only, idx is written only; no arrays overlap.
 * n >= 1, q >= 1 (runtime values, no assumptions about them).
 */

void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
{
    long t;

    for (t = 0; t < q; ++t) {
        const long key = keys[t];
        const long *base = sorted;
        long len = n;

        /* Invariant for p = base - sorted:
         *   - the answer lies in the closed range [p, p + len];
         *   - p + len <= n, so every element accessed below is inside sorted[].
         *
         * half = floor(len/2) >= 1 while len > 1, and len shrinks to
         * ceil(len/2), so at most ceil(log2(n)) iterations are executed.
         * The test is turned into a conditional move (no data-dependent branch).
         */
        while (len > 1) {
            const long half = len >> 1;
            /* Last element of the left half stays below key => answer >= p+half. */
            base += (base[half - 1] < key) ? half : 0;
            len -= half;
        }

        /* len == 1: the surviving range is [p, p+1]; p itself if base[0] >= key,
         * otherwise p+1 (which may be n). */
        idx[t] = (long)(base - sorted) + (long)(base[0] < key);
    }
}
