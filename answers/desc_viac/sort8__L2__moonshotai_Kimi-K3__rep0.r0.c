/* sort8: sort each consecutive block of 8 longs in-place.
 *
 * For each 0 <= g < n/8 the elements a[8g..8g+7] are permuted so that
 * a[8g] <= a[8g+1] <= ... <= a[8g+7].
 *
 * Uses an optimal (19 compare-exchange) sorting network per block.
 */

static inline void cmpxchg(long *x, long *y)
{
    long a = *x, b = *y;
    if (b < a) {
        *x = b;
        *y = a;
    }
}

void sort8(long n, long *a)
{
    for (long i = 0; i < n; i += 8) {
        long *p = a + i;

        cmpxchg(p + 0, p + 1);
        cmpxchg(p + 2, p + 3);
        cmpxchg(p + 4, p + 5);
        cmpxchg(p + 6, p + 7);

        cmpxchg(p + 0, p + 2);
        cmpxchg(p + 1, p + 3);
        cmpxchg(p + 4, p + 6);
        cmpxchg(p + 5, p + 7);

        cmpxchg(p + 1, p + 2);
        cmpxchg(p + 5, p + 6);
        cmpxchg(p + 0, p + 4);
        cmpxchg(p + 3, p + 7);

        cmpxchg(p + 1, p + 5);
        cmpxchg(p + 2, p + 6);

        cmpxchg(p + 1, p + 4);
        cmpxchg(p + 3, p + 6);

        cmpxchg(p + 2, p + 4);
        cmpxchg(p + 3, p + 5);

        cmpxchg(p + 3, p + 4);
    }
}
