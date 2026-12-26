/* Binary-search lower bound: for every key in keys[0..q-1], write into idx[t]
 * the index of the first element of sorted[0..n-1] that is >= keys[t].
 *
 * sorted is non-decreasing (duplicates allowed); keys/idx have q elements;
 * idx is written only; the arrays do not overlap; n >= 1, q >= 1.
 */

void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
{
    for (long t = 0; t < q; ++t) {
        long key = keys[t];
        long lo = 0;
        long hi = n;

        /* Invariant maintained by the loop:
         *     i <  lo  =>  sorted[i] <  key
         *     i >= hi  =>  sorted[i] >= key
         * so the answer always lies in [lo, hi].  Because sorted is
         * non-decreasing, the tests below extend the invariant to the whole
         * probed interval:
         *     sorted[mid] <  key  => every i <= mid has sorted[i] <  key
         *     sorted[mid] >= key  => every i >= mid has sorted[i] >= key
         */
        while (lo < hi) {
            long mid = lo + ((hi - lo) >> 1);
            if (sorted[mid] < key)
                lo = mid + 1;
            else
                hi = mid;
        }

        idx[t] = lo;
    }
}
