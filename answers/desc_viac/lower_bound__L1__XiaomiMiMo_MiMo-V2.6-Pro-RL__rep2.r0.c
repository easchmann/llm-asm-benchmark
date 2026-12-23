/*
 * lower_bound.c
 *
 * For every key k = keys[t] store into idx[t] the smallest i in [0, n] with
 *      i == n  ||  sorted[i] >= k
 * where sorted is non-decreasing (repeated values allowed).
 *
 * Strategy: binary search over the whole range [0, n].  Two cheap
 * pre-comparisons against sorted[0] and sorted[n-1] resolve the very common
 * "out of range" queries immediately.  The search loop is written with a
 * data-independent update of (lo, len) so that gcc can (and does) emit
 * conditional moves instead of unpredictable branches.
 *
 * Time:  O(q * log n)   Extra space: O(1)
 */

void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
{
    const long first = sorted[0];        /* n >= 1 is guaranteed          */
    const long last  = sorted[n - 1];

    for (long t = 0; t < q; ++t) {
        const long key = keys[t];
        long lo, len;

        /* Fast paths for keys outside the value range of sorted. */
        if (key <= first) {
            idx[t] = 0;
            continue;
        }
        if (key > last) {
            idx[t] = n;
            continue;
        }

        /*
         * Invariant: the answer lies in the half-open window
         *            [lo, lo + len)  inside [0, n).
         * half is the size of the left part; the middle element mid is
         * discarded from both parts.
         *   sorted[mid] <  key  ->  answer is right of mid:
         *                           lo  := mid + 1
         *                           len := len - half - 1
         *   sorted[mid] >= key  ->  answer is at most mid:
         *                           len := half
         */
        lo  = 0;
        len = n;

        while (len > 0) {
            const long half = len >> 1;
            const long mid  = lo + half;
            const long c    = (sorted[mid] < key);   /* 0 or 1 */

            lo  = c ? (mid + 1)     : lo;
            len = c ? (len - half - 1) : half;
        }

        idx[t] = lo;
    }
}
