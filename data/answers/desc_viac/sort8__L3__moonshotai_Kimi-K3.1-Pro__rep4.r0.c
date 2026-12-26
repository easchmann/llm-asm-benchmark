#define SORT8_CEX(p, i, j)                 \
    do {                                   \
        long sort8_x_ = (p)[i];            \
        long sort8_y_ = (p)[j];            \
        if (sort8_x_ > sort8_y_) {         \
            (p)[i] = sort8_y_;             \
            (p)[j] = sort8_x_;             \
        }                                  \
    } while (0)

void sort8(long n, long *a)
{
    for (long base = 0; base < n; base += 8) {
        long *p = a + base;

        /* A 19-comparator sorting network for eight elements. */
        SORT8_CEX(p, 0, 1);
        SORT8_CEX(p, 2, 3);
        SORT8_CEX(p, 4, 5);
        SORT8_CEX(p, 6, 7);

        SORT8_CEX(p, 0, 2);
        SORT8_CEX(p, 1, 3);
        SORT8_CEX(p, 4, 6);
        SORT8_CEX(p, 5, 7);

        SORT8_CEX(p, 1, 2);
        SORT8_CEX(p, 5, 6);
        SORT8_CEX(p, 0, 4);
        SORT8_CEX(p, 3, 7);

        SORT8_CEX(p, 1, 5);
        SORT8_CEX(p, 2, 6);

        SORT8_CEX(p, 1, 4);
        SORT8_CEX(p, 3, 6);

        SORT8_CEX(p, 2, 4);
        SORT8_CEX(p, 3, 5);

        SORT8_CEX(p, 3, 4);
    }
}

#undef SORT8_CEX
