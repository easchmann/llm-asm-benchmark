/*
 * lower_bound.c
 *
 *   void lower_bound(long n, const long *sorted, long q,
 *                    const long *keys, long *idx)
 *
 * sorted : n longs, non-decreasing (duplicates allowed)
 * keys   : q longs, in arbitrary order
 * idx    : q longs, output only
 *
 * For every key, idx[i] receives the position of the first element of sorted
 * that is not smaller than keys[i], or n when there is no such element.
 *
 * Strategy
 * --------
 * Every key is answered by a binary search, i.e. O(log n) time per key.
 * When the keys happen to be delivered in non-decreasing order, the answers
 * are non-decreasing as well: the search for a key may then answer from the
 * position found for the previous key, first doubling (galloping) the search
 * window until it brackets the answer and only then bisecting it.  Repeated
 * or close keys then cost almost nothing.
 *
 * A single cheap scan over the keys detects that situation.  It is only run
 * when the array is big enough for the scan to pay for itself, so the plain
 * binary search loop keeps its full speed on tiny inputs.
 */

/* First index in [lo, hi) whose element is not smaller than key, or hi when
 * there is none.  Requires 0 <= lo <= hi. */
static long binary_search_lower(const long *sorted, long lo, long hi, long key)
{
    while (lo < hi) {
        long mid = lo + ((hi - lo) >> 1);
        if (sorted[mid] < key)
            lo = mid + 1;
        else
            hi = mid;
    }
    return lo;
}

/* First index >= lo whose element is not smaller than key, or n.
 *
 * Preconditions: the array is non-decreasing, 0 <= lo <= n, and every index
 * below lo holds a value smaller than key (so the answer cannot be below lo).
 *
 * The window [lo, hi) is enlarged by doubling its width until hi == n or
 * sorted[hi] is not smaller than key; the answer is then bisected inside that
 * window.  Because the doubling is capped at n, no intermediate value can
 * overflow.
 */
static long search_from(const long *sorted, long n, long lo, long key)
{
    long step = 1;

    for (;;) {
        long remain = n - lo;
        long j;

        if (step >= remain)
            break;                    /* the window already reaches n */

        j = lo + step;
        if (sorted[j] >= key)
            return binary_search_lower(sorted, lo, j, key);

        lo = j;                       /* sorted[j] < key: answer is above j */

        if (step > (n - lo) / 2)      /* double, but never past n */
            step = n - lo;
        else
            step <<= 1;
    }
    return binary_search_lower(sorted, lo, n, key);
}

void lower_bound(long n, const long *sorted, long q,
                 const long *keys, long *idx)
{
    long i;

    if (n >= 16) {
        int weakly_sorted = 1;

        for (i = 1; i < q; ++i) {
            if (keys[i] < keys[i - 1]) {
                weakly_sorted = 0;
                break;
            }
        }

        if (weakly_sorted) {
            long prev = 0;

            if (q > 0) {
                idx[0] = binary_search_lower(sorted, 0, n, keys[0]);
                prev = idx[0];
            }
            for (i = 1; i < q; ++i) {
                prev = search_from(sorted, n, prev, keys[i]);
                idx[i] = prev;
            }
            return;
        }
    }

    for (i = 0; i < q; ++i)
        idx[i] = binary_search_lower(sorted, 0, n, keys[i]);
}
