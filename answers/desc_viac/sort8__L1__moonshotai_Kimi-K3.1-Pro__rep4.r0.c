#define SORT2(x, y)                 \
    do {                            \
        if ((x) > (y)) {            \
            long sort8_tmp = (x);   \
            (x) = (y);              \
            (y) = sort8_tmp;        \
        }                           \
    } while (0)

void sort8(long n, long *a)
{
    long i;

    for (i = 0; i < n; i += 8) {
        long x0 = a[i + 0];
        long x1 = a[i + 1];
        long x2 = a[i + 2];
        long x3 = a[i + 3];
        long x4 = a[i + 4];
        long x5 = a[i + 5];
        long x6 = a[i + 6];
        long x7 = a[i + 7];

        /* A 19-comparator sorting network for eight elements. */
        SORT2(x0, x2);
        SORT2(x1, x3);
        SORT2(x4, x6);
        SORT2(x5, x7);

        SORT2(x0, x4);
        SORT2(x1, x5);
        SORT2(x2, x6);
        SORT2(x3, x7);

        SORT2(x0, x1);
        SORT2(x2, x3);
        SORT2(x4, x5);
        SORT2(x6, x7);

        SORT2(x2, x4);
        SORT2(x3, x5);

        SORT2(x1, x4);
        SORT2(x3, x6);

        SORT2(x1, x2);
        SORT2(x3, x4);
        SORT2(x5, x6);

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

#undef SORT2
