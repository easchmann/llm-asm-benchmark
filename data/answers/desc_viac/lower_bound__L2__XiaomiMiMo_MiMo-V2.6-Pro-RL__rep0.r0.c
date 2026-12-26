/*
 * lower_bound
 *
 * For every key t compute
 *
 *     idx[t] = min { i in [0, n] : i = n or sorted[i] >= keys[t] }
 *
 * i.e. the index of the first element of the non-decreasing array `sorted`
 * that is greater than or equal to `keys[t]` (n if there is none).
 *
 * The inner loop is a binary search written so that it has a single,
 * fully predictable control flow: the update of the current window is done
 * with data-dependent arithmetic (which gcc compiles to cmov/setcc) instead
 * of data-dependent branches.  This avoids a pipeline flush on every level
 * of the search tree when the keys traverse different paths.
 *
 * Invariant: the answer lies in [base, base + len]; each step halves `len`,
 * so the loop runs ceil(log2(n)) + 1 times at most.
 *
 * No headers are required (only plain arithmetic and comparisons).
 */

void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
{
    const unsigned long count = (unsigned long)n;

    for (long t = 0; t < q; ++t) {
        const long key = keys[t];

        unsigned long base = 0UL;
        unsigned long len = count;

        while (len != 0UL) {
            const unsigned long half = len >> 1;          /* len / 2        */
            const unsigned long probe = base + half;      /* candidate      */
            const long v = sorted[probe];

            /* 1 if v < key (the answer is to the right), else 0 */
            const unsigned long less = (unsigned long)(v < key);

            /* base = less ? probe + 1 : base */
            base += less * (half + 1UL);

            /*
             * len' = less ? (len - half - 1) : half
             *      = half - less * ((len & 1) ^ 1)
             *
             * (the subtracted term is 0 or 1, and it is 1 only when
             *  len is even, in which case half >= 1, so no wrap-around)
             */
            len = half - less * ((len & 1UL) ^ 1UL);
        }

        idx[t] = (long)base;
    }
}
