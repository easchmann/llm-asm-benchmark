/*
 * lower_bound.c
 *
 * void lower_bound(long n, const long *sorted, long q,
 *                   const long *keys, long *idx);
 *
 * For every 0 <= t < q:
 *
 *   idx[t] = min { i in [0, n] : i == n or sorted[i] >= keys[t] }
 *
 * sorted[0..n-1] is non-decreasing (repeats allowed), keys[0..q-1] are the
 * queries, idx[0..q-1] is output-only. Arrays do not overlap; n >= 1, q >= 1.
 *
 * Plain C11, no headers required.
 */

void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
{
    long t;

    for (t = 0; t < q; ++t) {
        const long k = keys[t];
        long lo, hi, mid;

        /*
         * Fast paths for keys outside the value range of sorted[].
         * sorted[0] >= k            -> answer is 0
         * sorted[n-1] <  k          -> answer is n
         */
        if (k <= sorted[0]) {
            idx[t] = 0;
            continue;
        }
        if (k > sorted[n - 1]) {
            idx[t] = n;
            continue;
        }

        /*
         * Here sorted[0] < k <= sorted[n-1], therefore the answer lies in
         * [1, n-1]. The invariant maintained by the loop is:
         *   answer is in [lo, hi].
         * All index arithmetic stays in [0, n-1]; (hi - lo) is non-negative
         * and <= n-2, so no signed overflow can occur.
         */
        lo = 1;
        hi = n - 1;

        while (lo < hi) {
            mid = lo + ((hi - lo) >> 1);
            if (sorted[mid] < k) {
                lo = mid + 1;
            } else {
                hi = mid;
            }
        }

        idx[t] = lo;
    }
}
