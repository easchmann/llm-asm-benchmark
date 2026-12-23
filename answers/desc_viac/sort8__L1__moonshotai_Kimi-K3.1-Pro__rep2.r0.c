void sort8(long n, long *a)
{
    for (long base = 0; base < n; base += 8) {
        long *p = a + base;

        /* A 19-comparator sorting network for eight elements. */
#define COMPARE_SWAP(i, j)                 \
        do {                               \
            long cs_x = p[(i)];            \
            long cs_y = p[(j)];            \
            if (cs_x > cs_y) {             \
                p[(i)] = cs_y;             \
                p[(j)] = cs_x;             \
            }                              \
        } while (0)

        COMPARE_SWAP(0, 1);
        COMPARE_SWAP(2, 3);
        COMPARE_SWAP(4, 5);
        COMPARE_SWAP(6, 7);

        COMPARE_SWAP(0, 2);
        COMPARE_SWAP(1, 3);
        COMPARE_SWAP(4, 6);
        COMPARE_SWAP(5, 7);

        COMPARE_SWAP(1, 2);
        COMPARE_SWAP(5, 6);
        COMPARE_SWAP(0, 4);
        COMPARE_SWAP(3, 7);

        COMPARE_SWAP(1, 5);
        COMPARE_SWAP(2, 6);

        COMPARE_SWAP(1, 4);
        COMPARE_SWAP(3, 6);

        COMPARE_SWAP(2, 4);
        COMPARE_SWAP(3, 5);

        COMPARE_SWAP(3, 4);

#undef COMPARE_SWAP
    }
}
