/*
 * lower_bound: for each key in `keys` (q elements), store in `idx` the index
 * of the first element of the non-decreasing array `sorted` (n elements) that
 * is >= the key, or n when such an element does not exist.
 *
 * Each query is answered with an exact binary search: the loop is executed at
 * most ceil(log2(n + 1)) times, performs one memory read and one comparison
 * per iteration, and every accessed element is inside the array (0 <= mid < n).
 *
 * The loop maintains the invariant
 *     answer in [base, base + len]
 * and shrinks `len` to at most half on every iteration, so the result is valid
 * for any n >= 1 and q >= 1 given at runtime.
 */

void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
{
    long i;

    for (i = 0; i < q; ++i) {
        const long key = keys[i];
        long base = 0;
        long len = n;

        while (len > 0) {
            const long half = len >> 1;
            const long mid = base + half;

            if (sorted[mid] < key) {
                /* the first n elements below `mid` are all < key */
                base = mid + 1;
                len = len - half - 1;
            } else {
                /* sorted[mid] >= key: the answer is at most mid */
                len = half;
            }
        }

        /* base is the number of elements strictly smaller than key */
        idx[i] = base;
    }
}
