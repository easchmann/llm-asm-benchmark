/* sort8: sort each group of 8 consecutive elements of a in ascending order.
 * n is a positive multiple of 8.
 *
 * Uses Batcher's odd-even mergesort network for 8 elements (19 optimal
 * compare-exchange operations), applied to values held in registers.
 */

static inline void ce(long *x, long *y)
{
    long u = *x, v = *y;
    long lo = u < v ? u : v;
    long hi = u < v ? v : u;
    *x = lo;
    *y = hi;
}

void sort8(long n, long *a)
{
    for (long i = 0; i < n; i += 8) {
        long x0 = a[i + 0];
        long x1 = a[i + 1];
        long x2 = a[i + 2];
        long x3 = a[i + 3];
        long x4 = a[i + 4];
        long x5 = a[i + 5];
        long x6 = a[i + 6];
        long x7 = a[i + 7];

        /* sort the two halves (0..3) and (4..7) */
        ce(&x0, &x1); ce(&x2, &x3); ce(&x4, &x5); ce(&x6, &x7);
        ce(&x0, &x2); ce(&x1, &x3); ce(&x4, &x6); ce(&x5, &x7);
        ce(&x1, &x2); ce(&x5, &x6);

        /* odd-even merge of the two sorted halves */
        ce(&x0, &x4); ce(&x1, &x5); ce(&x2, &x6); ce(&x3, &x7);
        ce(&x2, &x4); ce(&x3, &x5);
        ce(&x1, &x2); ce(&x3, &x4); ce(&x5, &x6);

        a[i + 0] = x0;
        a[i + 1] = x1;
        a[i + 2] = x2;
        a[i + 3] = x3;
        a[i + 4] = x4;
        a[i + 5] = x5;
        a[i + 6] = x6;
        a[i + 7] = x7;
    }
}
