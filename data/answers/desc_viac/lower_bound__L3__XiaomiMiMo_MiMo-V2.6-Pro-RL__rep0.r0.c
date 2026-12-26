/*
 * lower_bound - generic lower-bound search for a batch of keys.
 *
 * For each i in [0, q), stores the position of the first element of
 * sorted[] that is >= keys[i], or n if no such element exists, into idx[i].
 */

void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
{
    const long *base = sorted;
    long i;

    for (i = 0; i < q; ++i) {
        const long key = keys[i];
        /* Search window is [p, p + len); answer lies inside it. */
        const long *p = base;
        long len = n;

        while (len > 0) {
            long half = len >> 1;          /* floor(len / 2)          */
            const long *probe = p + half;  /* middle of the window    */
            const long right = (*probe < key); /* need to go right?   */

            /* Branch-free window update (typically compiled to cmov). */
            p = right ? probe + 1 : p;
            len = right ? len - half - 1 : half;
        }

        idx[i] = (long)(p - base);
    }
}
