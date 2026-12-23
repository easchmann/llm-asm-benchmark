void sort8(long n, long *a)
{
    for (long base = 0; base < n; base += 8) {
        long *p = a + base;

#define CMP_SWAP(i, j)                  \
        do {                            \
            long x = p[(i)];            \
            long y = p[(j)];            \
            if (y < x) {                \
                p[(i)] = y;             \
                p[(j)] = x;             \
            }                           \
        } while (0)

        CMP_SWAP(0, 2);
        CMP_SWAP(1, 3);
        CMP_SWAP(4, 6);
        CMP_SWAP(5, 7);

        CMP_SWAP(0, 4);
        CMP_SWAP(1, 5);
        CMP_SWAP(2, 6);
        CMP_SWAP(3, 7);

        CMP_SWAP(0, 1);
        CMP_SWAP(2, 3);
        CMP_SWAP(4, 5);
        CMP_SWAP(6, 7);

        CMP_SWAP(2, 4);
        CMP_SWAP(3, 5);

        CMP_SWAP(1, 4);
        CMP_SWAP(3, 6);

        CMP_SWAP(1, 2);
        CMP_SWAP(3, 4);
        CMP_SWAP(5, 6);

#undef CMP_SWAP
    }
}
