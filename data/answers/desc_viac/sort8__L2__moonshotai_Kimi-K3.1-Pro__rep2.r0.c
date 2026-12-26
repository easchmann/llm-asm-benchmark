static inline void compare_swap(long *x, long *y)
{
    long u = *x;
    long v = *y;

    if (v < u) {
        *x = v;
        *y = u;
    }
}

void sort8(long n, long *a)
{
    for (long i = 0; i < n; i += 8) {
        long *p = a + i;

        /* 19-comparator sorting network for eight elements. */
        compare_swap(p + 0, p + 2);
        compare_swap(p + 1, p + 3);
        compare_swap(p + 4, p + 6);
        compare_swap(p + 5, p + 7);

        compare_swap(p + 0, p + 4);
        compare_swap(p + 1, p + 5);
        compare_swap(p + 2, p + 6);
        compare_swap(p + 3, p + 7);

        compare_swap(p + 0, p + 1);
        compare_swap(p + 2, p + 3);
        compare_swap(p + 4, p + 5);
        compare_swap(p + 6, p + 7);

        compare_swap(p + 2, p + 4);
        compare_swap(p + 3, p + 5);

        compare_swap(p + 1, p + 4);
        compare_swap(p + 3, p + 6);

        compare_swap(p + 1, p + 2);
        compare_swap(p + 3, p + 4);
        compare_swap(p + 5, p + 6);
    }
}
