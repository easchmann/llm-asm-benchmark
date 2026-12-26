/* sort8.c
 *
 * Sorts each consecutive group of 8 elements of `a` into ascending order,
 * in place. Uses a fixed 19-comparator Batcher odd-even mergesort network
 * per group of 8, which gcc compiles into branchless conditional moves.
 *
 * n is a positive multiple of 8 (guaranteed by the caller).
 */

void sort8(long n, long *a)
{
    /* Ascending compare-exchange. */
#define CE8(x, y)                              \
    do {                                       \
        if ((x) > (y)) {                       \
            long _t = (x);                     \
            (x) = (y);                         \
            (y) = _t;                          \
        }                                      \
    } while (0)

    for (long off = 0; off < n; off += 8) {
        long *p = a + off;
        long x0 = p[0], x1 = p[1], x2 = p[2], x3 = p[3];
        long x4 = p[4], x5 = p[5], x6 = p[6], x7 = p[7];

        /* Sort first half (0..3) ascending:
         *   sort pairs, then odd-even merge of two sorted pairs. */
        CE8(x0, x1);
        CE8(x2, x3);
        CE8(x0, x2);
        CE8(x1, x3);
        CE8(x1, x2);

        /* Sort second half (4..7) ascending. */
        CE8(x4, x5);
        CE8(x6, x7);
        CE8(x4, x6);
        CE8(x5, x7);
        CE8(x5, x6);

        /* Odd-even merge of the two sorted halves. */
        CE8(x0, x4);
        CE8(x2, x6);
        CE8(x2, x4);
        CE8(x1, x5);
        CE8(x3, x7);
        CE8(x3, x5);
        CE8(x1, x2);
        CE8(x3, x4);
        CE8(x5, x6);

        p[0] = x0; p[1] = x1; p[2] = x2; p[3] = x3;
        p[4] = x4; p[5] = x5; p[6] = x6; p[7] = x7;
    }

#undef CE8
}
