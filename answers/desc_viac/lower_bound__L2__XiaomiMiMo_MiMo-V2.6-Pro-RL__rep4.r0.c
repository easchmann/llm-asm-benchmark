/*
 * void lower_bound(long n, const long *sorted, long q,
 *                  const long *keys, long *idx)
 *
 * For every t in [0, q) the function writes
 *
 *     idx[t] = min { i in [0, n] : (i == n) || sorted[i] >= keys[t] }
 *
 * 'sorted' is non-decreasing and may contain duplicates; 'idx' is
 * output only.
 *
 * Every query is answered with a binary search whose inner loop contains
 * no data-dependent control flow: the window update is done with
 * conditional moves (or an equivalent select), so the only executed
 * branch is the perfectly predictable loop back-edge.  A query costs
 * exactly ceil(log2(n)) iterations, plus O(1) work for keys that lie
 * outside the value range of the array.
 */

void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
{
    const long *const arr = sorted;
    const long lo_val = arr[0];       /* smallest value in the array */
    const long hi_val = arr[n - 1];   /* largest  value in the array */

    for (long t = 0; t < q; ++t) {
        const long key = keys[t];
        const long *base;
        long size;

        /* Trivial answers for keys outside of [lo_val, hi_val]. */
        if (key <= lo_val) {
            idx[t] = 0;
            continue;
        }
        if (hi_val < key) {
            idx[t] = n;
            continue;
        }

        /*
         * Invariant: the answer is a valid index inside the closed window
         * [base, base + size], and size >= 1 always holds.
         *
         * Put half = size / 2 and look at the element at index
         * base + half - 1 (it is always inside the array):
         *
         *   - if it is < key, then all of the first 'half' elements of the
         *     window are < key, so the answer lies in
         *     [base + half, base + size]; exactly the window obtained by
         *     advancing 'base' by 'half' and subtracting 'half' from size.
         *
         *   - otherwise the answer is <= base + half - 1, which is inside
         *     the (no larger) window [base, base + size - half].
         *
         * Since the update of 'size' is unconditional
         * (size <- size - half = ceil(size/2)) and is at least 1, the loop
         * runs exactly ceil(log2(n)) times and finishes with size == 1.
         */
        base = arr;
        size = n;
        while (size > 1) {
            const long half = size >> 1;
            const long v = base[half - 1];
            const long *advanced = base + half;

            base = (v < key) ? advanced : base;
            size -= half;
        }

        /* size == 1: the answer is 'base' or 'base + 1'. */
        idx[t] = (long)(base - arr) + (long)(base[0] < key);
    }
}
