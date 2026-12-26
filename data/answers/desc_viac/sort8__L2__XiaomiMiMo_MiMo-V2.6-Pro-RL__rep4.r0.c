/*
 * sort8 : sort every group of eight consecutive 64-bit signed integers in place.
 *
 * Each block of eight values is ordered with the classic 8-input bitonic
 * sorting network: 6 levels of 4 compare/exchange operations (24 in total,
 * which is optimal for this network family).  Every compare/exchange is
 * written as a branchless min/max, so the generated code contains no data
 * dependent branches and no unpredictable jumps.
 *
 * n is a positive multiple of 8; the groups are a[8g .. 8g+7], 0 <= g < n/8.
 */

/* x <- min(x,y),  y <- max(x,y) */
#define CMP_MINMAX(x, y)                                      \
    do {                                                      \
        long _cm_u = (x), _cm_v = (y);                        \
        long _cm_lo = _cm_u < _cm_v ? _cm_u : _cm_v;          \
        long _cm_hi = _cm_u < _cm_v ? _cm_v : _cm_u;          \
        (x) = _cm_lo;                                         \
        (y) = _cm_hi;                                         \
    } while (0)

/* same comparator with the two outputs exchanged:  x <- max(x,y), y <- min(x,y) */
#define CMP_MINMAX_REV(x, y) CMP_MINMAX((y), (x))

void sort8(long n, long *a)
{
    long g;

    for (g = 0; g < n; g += 8) {
        long x0 = a[g + 0];
        long x1 = a[g + 1];
        long x2 = a[g + 2];
        long x3 = a[g + 3];
        long x4 = a[g + 4];
        long x5 = a[g + 5];
        long x6 = a[g + 6];
        long x7 = a[g + 7];

        /* level 1 (distance 1): up, down, up, down */
        CMP_MINMAX(x0, x1);
        CMP_MINMAX_REV(x2, x3);
        CMP_MINMAX(x4, x5);
        CMP_MINMAX_REV(x6, x7);

        /* level 2 (distance 2): up, up, down, down */
        CMP_MINMAX(x0, x2);
        CMP_MINMAX(x1, x3);
        CMP_MINMAX_REV(x4, x6);
        CMP_MINMAX_REV(x5, x7);

        /* level 3 (distance 1): up, up, down, down */
        CMP_MINMAX(x0, x1);
        CMP_MINMAX(x2, x3);
        CMP_MINMAX_REV(x4, x5);
        CMP_MINMAX_REV(x6, x7);

        /* level 4 (distance 4): all up */
        CMP_MINMAX(x0, x4);
        CMP_MINMAX(x1, x5);
        CMP_MINMAX(x2, x6);
        CMP_MINMAX(x3, x7);

        /* level 5 (distance 2): all up */
        CMP_MINMAX(x0, x2);
        CMP_MINMAX(x1, x3);
        CMP_MINMAX(x4, x6);
        CMP_MINMAX(x5, x7);

        /* level 6 (distance 1): all up */
        CMP_MINMAX(x0, x1);
        CMP_MINMAX(x2, x3);
        CMP_MINMAX(x4, x5);
        CMP_MINMAX(x6, x7);

        a[g + 0] = x0;
        a[g + 1] = x1;
        a[g + 2] = x2;
        a[g + 3] = x3;
        a[g + 4] = x4;
        a[g + 5] = x5;
        a[g + 6] = x6;
        a[g + 7] = x7;
    }
}

#undef CMP_MINMAX_REV
#undef CMP_MINMAX
