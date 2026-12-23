#define SORT8_ORDER(x, y)                                   \
    do {                                                    \
        const long sx_ = (x);                               \
        const long sy_ = (y);                               \
        const long lo_ = sx_ < sy_ ? sx_ : sy_;             \
        const long hi_ = sx_ < sy_ ? sy_ : sx_;             \
        (x) = lo_;                                          \
        (y) = hi_;                                          \
    } while (0)

void sort8(long n, long *a)
{
    for (long base = 0; base < n; base += 8) {
        long * const p = a + base;
        long v0 = p[0];
        long v1 = p[1];
        long v2 = p[2];
        long v3 = p[3];
        long v4 = p[4];
        long v5 = p[5];
        long v6 = p[6];
        long v7 = p[7];

        /* Optimal 19-comparator sorting network for eight values. */
        SORT8_ORDER(v0, v1);
        SORT8_ORDER(v2, v3);
        SORT8_ORDER(v4, v5);
        SORT8_ORDER(v6, v7);

        SORT8_ORDER(v0, v2);
        SORT8_ORDER(v1, v3);
        SORT8_ORDER(v4, v6);
        SORT8_ORDER(v5, v7);

        SORT8_ORDER(v1, v2);
        SORT8_ORDER(v5, v6);
        SORT8_ORDER(v0, v4);
        SORT8_ORDER(v3, v7);

        SORT8_ORDER(v1, v5);
        SORT8_ORDER(v2, v6);

        SORT8_ORDER(v1, v4);
        SORT8_ORDER(v3, v6);

        SORT8_ORDER(v2, v4);
        SORT8_ORDER(v3, v5);

        SORT8_ORDER(v3, v4);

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

#undef SORT8_ORDER
