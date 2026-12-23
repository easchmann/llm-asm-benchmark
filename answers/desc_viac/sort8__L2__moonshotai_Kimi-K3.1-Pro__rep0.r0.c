#define COMPARE_SWAP(x, y)                     \
    do {                                       \
        long sx_ = (x);                        \
        long sy_ = (y);                        \
        (x) = sx_ < sy_ ? sx_ : sy_;           \
        (y) = sx_ < sy_ ? sy_ : sx_;           \
    } while (0)

void sort8(long n, long *a)
{
    long i;

    for (i = 0; i < n; i += 8) {
        long *p = a + i;
        long x0 = p[0];
        long x1 = p[1];
        long x2 = p[2];
        long x3 = p[3];
        long x4 = p[4];
        long x5 = p[5];
        long x6 = p[6];
        long x7 = p[7];

        /* Batcher odd-even mergesort network: 19 compare-exchanges. */
        COMPARE_SWAP(x0, x1);
        COMPARE_SWAP(x2, x3);
        COMPARE_SWAP(x4, x5);
        COMPARE_SWAP(x6, x7);

        COMPARE_SWAP(x0, x2);
        COMPARE_SWAP(x1, x3);
        COMPARE_SWAP(x4, x6);
        COMPARE_SWAP(x5, x7);

        COMPARE_SWAP(x1, x2);
        COMPARE_SWAP(x5, x6);

        COMPARE_SWAP(x0, x4);
        COMPARE_SWAP(x1, x5);
        COMPARE_SWAP(x2, x6);
        COMPARE_SWAP(x3, x7);

        COMPARE_SWAP(x2, x4);
        COMPARE_SWAP(x3, x5);

        COMPARE_SWAP(x1, x2);
        COMPARE_SWAP(x3, x4);
        COMPARE_SWAP(x5, x6);

        p[0] = x0;
        p[1] = x1;
        p[2] = x2;
        p[3] = x3;
        p[4] = x4;
        p[5] = x5;
        p[6] = x6;
        p[7] = x7;
    }
}

#undef COMPARE_SWAP
