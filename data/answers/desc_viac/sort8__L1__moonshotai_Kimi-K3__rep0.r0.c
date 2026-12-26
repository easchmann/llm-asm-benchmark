#define SORT2(x, y)                                      \
    do {                                                 \
        long const x_ = (x);                             \
        long const y_ = (y);                             \
        (x) = (x_ < y_) ? x_ : y_;                       \
        (y) = (x_ < y_) ? y_ : x_;                       \
    } while (0)

void sort8(long n, long *a)
{
    while (n > 0) {
        long x0 = a[0];
        long x1 = a[1];
        long x2 = a[2];
        long x3 = a[3];
        long x4 = a[4];
        long x5 = a[5];
        long x6 = a[6];
        long x7 = a[7];

        /* A 19-comparator sorting network for eight values. */
        SORT2(x0, x1);
        SORT2(x2, x3);
        SORT2(x4, x5);
        SORT2(x6, x7);

        SORT2(x0, x2);
        SORT2(x1, x3);
        SORT2(x4, x6);
        SORT2(x5, x7);

        SORT2(x1, x2);
        SORT2(x5, x6);

        SORT2(x0, x4);
        SORT2(x1, x5);
        SORT2(x2, x6);
        SORT2(x3, x7);

        SORT2(x2, x4);
        SORT2(x3, x5);

        SORT2(x1, x2);
        SORT2(x3, x4);
        SORT2(x5, x6);

        a[0] = x0;
        a[1] = x1;
        a[2] = x2;
        a[3] = x3;
        a[4] = x4;
        a[5] = x5;
        a[6] = x6;
        a[7] = x7;

        a += 8;
        n -= 8;
    }
}

#undef SORT2
