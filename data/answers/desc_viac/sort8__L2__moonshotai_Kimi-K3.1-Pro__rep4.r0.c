void sort8(long n, long *a)
{
    for (long p = 0; p < n; p += 8) {
        long x0 = a[p + 0];
        long x1 = a[p + 1];
        long x2 = a[p + 2];
        long x3 = a[p + 3];
        long x4 = a[p + 4];
        long x5 = a[p + 5];
        long x6 = a[p + 6];
        long x7 = a[p + 7];

#define SORT2(i, j)             \
        do {                    \
            if (x##j < x##i) {  \
                long t = x##i;  \
                x##i = x##j;    \
                x##j = t;       \
            }                   \
        } while (0)

        SORT2(0, 2); SORT2(1, 3); SORT2(4, 6); SORT2(5, 7);
        SORT2(0, 4); SORT2(1, 5); SORT2(2, 6); SORT2(3, 7);
        SORT2(0, 1); SORT2(2, 3); SORT2(4, 5); SORT2(6, 7);
        SORT2(2, 4); SORT2(3, 5);
        SORT2(1, 4); SORT2(3, 6);
        SORT2(1, 2); SORT2(3, 4); SORT2(5, 6);

#undef SORT2

        a[p + 0] = x0;
        a[p + 1] = x1;
        a[p + 2] = x2;
        a[p + 3] = x3;
        a[p + 4] = x4;
        a[p + 5] = x5;
        a[p + 6] = x6;
        a[p + 7] = x7;
    }
}
