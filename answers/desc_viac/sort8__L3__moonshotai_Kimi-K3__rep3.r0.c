/*
 * sort8: sort each consecutive group of 8 elements of a into ascending
 * order, in place.  n is a positive multiple of 8.
 *
 * Each block is sorted with the optimal 19-comparator sorting network
 * for 8 inputs.
 */

static void cmp_swap(long *x, long *y)
{
    long a = *x, b = *y;

    if (a > b) {
        *x = b;
        *y = a;
    }
}

void sort8(long n, long *a)
{
    long i;

    for (i = 0; i < n; i += 8) {
        long *p = a + i;

        cmp_swap(p + 0, p + 2); cmp_swap(p + 1, p + 3);
        cmp_swap(p + 4, p + 6); cmp_swap(p + 5, p + 7);

        cmp_swap(p + 0, p + 4); cmp_swap(p + 1, p + 5);
        cmp_swap(p + 2, p + 6); cmp_swap(p + 3, p + 7);

        cmp_swap(p + 0, p + 1); cmp_swap(p + 2, p + 3);
        cmp_swap(p + 4, p + 5); cmp_swap(p + 6, p + 7);

        cmp_swap(p + 2, p + 4); cmp_swap(p + 3, p + 5);

        cmp_swap(p + 1, p + 4); cmp_swap(p + 3, p + 6);

        cmp_swap(p + 1, p + 2); cmp_swap(p + 3, p + 4);
        cmp_swap(p + 5, p + 6);
    }
}
