#define SORT8_CE(x, y)                                                  \
    do {                                                                \
        long sort8_mask = -((x) > (y));                                 \
        long sort8_diff = ((x) ^ (y)) & sort8_mask;                     \
        (x) ^= sort8_diff;                                              \
        (y) ^= sort8_diff;                                              \
    } while (0)

void sort8(long n, long *a)
{
    for (long g = 0; g < n; g += 8) {
        long *v = a + g;

        long x0 = v[0];
        long x1 = v[1];
        long x2 = v[2];
        long x3 = v[3];
        long x4 = v[4];
        long x5 = v[5];
        long x6 = v[6];
        long x7 = v[7];

        SORT8_CE(x0, x1);
        SORT8_CE(x2, x3);
        SORT8_CE(x4, x5);
        SORT8_CE(x6, x7);
        SORT8_CE(x0, x2);
        SORT8_CE(x1, x3);
        SORT8_CE(x4, x6);
        SORT8_CE(x5, x7);
        SORT8_CE(x1, x2);
        SORT8_CE(x5, x6);
        SORT8_CE(x0, x4);
        SORT8_CE(x3, x7);
        SORT8_CE(x1, x5);
        SORT8_CE(x2, x6);
        SORT8_CE(x1, x4);
        SORT8_CE(x3, x6);
        SORT8_CE(x2, x4);
        SORT8_CE(x3, x5);
        SORT8_CE(x3, x4);

        v[0] = x0;
        v[1] = x1;
        v[2] = x2;
        v[3] = x3;
        v[4] = x4;
        v[5] = x5;
        v[6] = x6;
        v[7] = x7;
    }
}

#undef SORT8_CE
