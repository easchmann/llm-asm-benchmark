/* sort8.c
 *
 *   void sort8(long n, long *a);
 *
 * Sorts every consecutive block of 8 elements of 'a' into ascending order,
 * in place.  'n' is a positive multiple of 8 and 'a' holds 'n' long values.
 *
 * Each block of 8 is sorted with Batcher's odd-even mergesort *network* of 19
 * compare-exchange (min/max) operations.  It is branch free, predictable and
 * works for any 64-bit signed values (only comparisons, never subtraction,
 * so nothing can overflow).  Correctness follows from the 0/1 principle:
 * the two 2-by-2 merges are the standard 3-comparator merge networks, and the
 * final 3 cross comparisons sort the interleaved even/odd results for every
 * 0/1 pattern of the two input runs.
 *
 *   phase 1) sort the four pairs     : (0,1) (2,3) (4,5) (6,7)
 *   phase 2) merge pairs to 4-runs   : (0,2) (1,3) (1,2) | (4,6) (5,7) (5,6)
 *   phase 3) odd-even merge 4+4      : (0,4) (2,6) (2,4)   even subsequence
 *                                      (1,5) (3,7) (3,5)   odd  subsequence
 *                                      (1,2) (3,4) (5,6)   cross step
 *
 * All work is done on local variables; a block touches memory only
 * 8 loads + 8 stores.
 */

#define SORT8_MINMAX(x, y)                               \
    do {                                                 \
        const long sort8_u_ = (x);                       \
        const long sort8_v_ = (y);                       \
        (x) = sort8_u_ < sort8_v_ ? sort8_u_ : sort8_v_;  \
        (y) = sort8_u_ < sort8_v_ ? sort8_v_ : sort8_u_;  \
    } while (0)

void sort8(long n, long *a)
{
    const long *end = a + n;
    long *p = a;

    while (p != end) {
        long v0 = p[0], v1 = p[1], v2 = p[2], v3 = p[3];
        long v4 = p[4], v5 = p[5], v6 = p[6], v7 = p[7];

        /* phase 1: sort the four pairs */
        SORT8_MINMAX(v0, v1);
        SORT8_MINMAX(v2, v3);
        SORT8_MINMAX(v4, v5);
        SORT8_MINMAX(v6, v7);

        /* phase 2: merge the pairs into two sorted runs of four */
        SORT8_MINMAX(v0, v2);
        SORT8_MINMAX(v1, v3);
        SORT8_MINMAX(v1, v2);
        SORT8_MINMAX(v4, v6);
        SORT8_MINMAX(v5, v7);
        SORT8_MINMAX(v5, v6);

        /* phase 3: odd-even merge of the two sorted runs of four */
        SORT8_MINMAX(v0, v4);
        SORT8_MINMAX(v2, v6);
        SORT8_MINMAX(v2, v4);
        SORT8_MINMAX(v1, v5);
        SORT8_MINMAX(v3, v7);
        SORT8_MINMAX(v3, v5);
        SORT8_MINMAX(v1, v2);
        SORT8_MINMAX(v3, v4);
        SORT8_MINMAX(v5, v6);

        p[0] = v0; p[1] = v1; p[2] = v2; p[3] = v3;
        p[4] = v4; p[5] = v5; p[6] = v6; p[7] = v7;

        p += 8;
    }
}
