#define COMPARE_SWAP(i, j)                  \
    do {                                    \
        const long x = v##i;                \
        const long y = v##j;                \
        v##i = x < y ? x : y;               \
        v##j = x < y ? y : x;               \
    } while (0)

void sort8(long n, long *a)
{
    for (long base = 0; base < n; base += 8) {
        long *p = a + base;

        long v0 = p[0];
        long v1 = p[1];
        long v2 = p[2];
        long v3 = p[3];
        long v4 = p[4];
        long v5 = p[5];
        long v6 = p[6];
        long v7 = p[7];

        /* A 19-comparator sorting network for eight elements. */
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

        p[0] = v0;
        p[1] = v1;
        p[2] = v2;
        p[3] = v3;
        p[4] = v4;
        p[5] = v5;
        p[6] = v6;
        p[7] = v7;
    }
}

#undef COMPARE_SWAP
