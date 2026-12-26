/* Sorts each group of 8 consecutive elements of a[n] into ascending order.
   n is a positive multiple of 8. Uses an optimal 19-comparator sorting
   network applied to each group in place. */

static void sort8_exchange(long *a, long i, long j)
{
    long x = a[i];
    long y = a[j];
    long lo = x < y ? x : y;
    long hi = x < y ? y : x;
    a[i] = lo;
    a[j] = hi;
}

static void sort8_net(long *p)
{
    /* Optimal sorting network for 8 elements (19 comparators). */
    sort8_exchange(p, 0, 1);
    sort8_exchange(p, 2, 3);
    sort8_exchange(p, 4, 5);
    sort8_exchange(p, 6, 7);
    sort8_exchange(p, 0, 2);
    sort8_exchange(p, 1, 3);
    sort8_exchange(p, 4, 6);
    sort8_exchange(p, 5, 7);
    sort8_exchange(p, 1, 2);
    sort8_exchange(p, 5, 6);
    sort8_exchange(p, 0, 4);
    sort8_exchange(p, 3, 7);
    sort8_exchange(p, 1, 5);
    sort8_exchange(p, 2, 6);
    sort8_exchange(p, 1, 4);
    sort8_exchange(p, 3, 6);
    sort8_exchange(p, 2, 4);
    sort8_exchange(p, 3, 5);
    sort8_exchange(p, 3, 4);
}

void sort8(long n, long *a)
{
    long groups = n / 8;
    for (long g = 0; g < groups; g++) {
        sort8_net(a + 8 * g);
    }
}
