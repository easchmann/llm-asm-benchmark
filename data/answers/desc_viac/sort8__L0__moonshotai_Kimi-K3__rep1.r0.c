/* sort8: sorts each consecutive block of 8 longs using a fixed
   19-comparator sorting network.  n is a positive multiple of 8. */

#define CMPSWAP(x, y)           \
    do {                        \
        long lo_ = (x);         \
        long hi_ = (y);         \
        if (lo_ > hi_) {        \
            (x) = hi_;          \
            (y) = lo_;          \
        }                       \
    } while (0)

void sort8(long n, long *a)
{
    for (long g = 0; g < n; g += 8) {
        long *v = a + g;

        long v0 = v[0], v1 = v[1], v2 = v[2], v3 = v[3];
        long v4 = v[4], v5 = v[5], v6 = v[6], v7 = v[7];

        CMPSWAP(v0, v1); CMPSWAP(v2, v3); CMPSWAP(v4, v5); CMPSWAP(v6, v7);
        CMPSWAP(v0, v2); CMPSWAP(v1, v3); CMPSWAP(v4, v6); CMPSWAP(v5, v7);
        CMPSWAP(v1, v2); CMPSWAP(v5, v6);
        CMPSWAP(v0, v4); CMPSWAP(v3, v7); CMPSWAP(v1, v5); CMPSWAP(v2, v6);
        CMPSWAP(v1, v4); CMPSWAP(v3, v6); CMPSWAP(v2, v4); CMPSWAP(v3, v5);
        CMPSWAP(v3, v4);

        v[0] = v0; v[1] = v1; v[2] = v2; v[3] = v3;
        v[4] = v4; v[5] = v5; v[6] = v6; v[7] = v7;
    }
}
