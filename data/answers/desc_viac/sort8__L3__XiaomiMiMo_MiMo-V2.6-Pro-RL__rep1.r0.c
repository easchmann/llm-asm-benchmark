/* sort8.c
 *
 * void sort8(long n, long *a)
 *
 * Sorts every consecutive group of 8 elements of a[] into ascending order,
 * in place.  n is a positive multiple of 8 and a[] holds n signed 64-bit
 * longs.  Plain C11, no library headers required.
 *
 * Each group of eight is sorted with a fixed sorting network:
 *   - two 5-comparator 4-sorters (for a[0..3] and a[4..7]),
 *   - the 9-comparator odd-even merge of the two sorted runs.
 * Total: 19 compare-and-exchange operations, all of them branch-free
 * (the compiler can emit cmov), so the running time is completely
 * data independent.
 */

/* Sort the eight elements p[0..7] into ascending order. */
static inline void sort8_group(long *p)
{
    long v0 = p[0], v1 = p[1], v2 = p[2], v3 = p[3];
    long v4 = p[4], v5 = p[5], v6 = p[6], v7 = p[7];

    /* Compare-and-swap: after it, the smaller value is in the first
       argument and the larger one in the second. */
#define CS(x, y)                        \
    do {                                \
        long cx = (x);                  \
        long cy = (y);                  \
        long clo = (cx < cy) ? cx : cy; \
        long chi = (cx < cy) ? cy : cx; \
        (x) = clo;                      \
        (y) = chi;                      \
    } while (0)

    /* Sort v0..v3 (5 comparators). */
    CS(v0, v1);
    CS(v2, v3);
    CS(v0, v2);
    CS(v1, v3);
    CS(v1, v2);

    /* Sort v4..v7 (5 comparators). */
    CS(v4, v5);
    CS(v6, v7);
    CS(v4, v6);
    CS(v5, v7);
    CS(v5, v6);

    /* Odd-even merge of the two sorted runs (9 comparators). */
    CS(v0, v4); CS(v3, v7);
    CS(v1, v5); CS(v2, v6);
    CS(v1, v4); CS(v3, v6);
    CS(v2, v4); CS(v3, v5);
    CS(v3, v4);

#undef CS

    p[0] = v0; p[1] = v1; p[2] = v2; p[3] = v3;
    p[4] = v4; p[5] = v5; p[6] = v6; p[7] = v7;
}

void sort8(long n, long *a)
{
    long i;

    for (i = 0; i < n; i += 8)
        sort8_group(a + i);
}
