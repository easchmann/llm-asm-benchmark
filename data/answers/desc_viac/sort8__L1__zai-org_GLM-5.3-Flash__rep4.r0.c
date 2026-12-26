/* sort8.c
 *
 * Sorts each group of 8 consecutive elements into ascending order, in place.
 * Uses a bitonic sorting network (24 compare-exchanges per group of 8),
 * expressed with branchless min/max operations.
 *
 * Correctness sketch (bitonic sort theorem):
 *  1. Elements 0..3 are sorted ascending and elements 4..7 descending,
 *     forming a bitonic sequence of length 8.
 *  2. A bitonic sequence is merged ascending by a "half-cleaner"
 *     (compare-exchange (i, i+4), min to the low index), after which both
 *     halves are bitonic and every element of the first half is <= every
 *     element of the second half; sorting each half ascending finishes
 *     the merge. The 4-element merges inside are the same construction.
 */

#define CMP_ASC(x, y)                                        \
    do {                                                     \
        long lo_, hi_;                                       \
        if ((x) < (y)) { lo_ = (x); hi_ = (y); }             \
        else           { lo_ = (y); hi_ = (x); }             \
        (x) = lo_;                                           \
        (y) = hi_;                                           \
    } while (0)

#define CMP_DESC(x, y)                                       \
    do {                                                     \
        long lo_, hi_;                                       \
        if ((x) < (y)) { lo_ = (x); hi_ = (y); }             \
        else           { lo_ = (y); hi_ = (x); }             \
        (x) = hi_;                                           \
        (y) = lo_;                                           \
    } while (0)

void sort8(long n, long *a)
{
    long g;

    for (g = 0; g < n; g += 8) {
        long *p = a + g;
        long a0 = p[0], a1 = p[1], a2 = p[2], a3 = p[3];
        long a4 = p[4], a5 = p[5], a6 = p[6], a7 = p[7];

        /* Sort first half ascending. */
        CMP_ASC(a0, a1);
        CMP_DESC(a2, a3);
        /* Merge 0..3 ascending. */
        CMP_ASC(a0, a2);
        CMP_ASC(a1, a3);
        CMP_ASC(a0, a1);
        CMP_ASC(a2, a3);

        /* Sort second half descending (to build the bitonic sequence). */
        CMP_DESC(a4, a5);
        CMP_ASC(a6, a7);
        /* Merge 4..7 descending. */
        CMP_DESC(a4, a6);
        CMP_DESC(a5, a7);
        CMP_DESC(a4, a5);
        CMP_DESC(a6, a7);

        /* Now [0..7] is bitonic: merge ascending. */
        /* Half-cleaner on (i, i+4). */
        CMP_ASC(a0, a4);
        CMP_ASC(a1, a5);
        CMP_ASC(a2, a6);
        CMP_ASC(a3, a7);
        /* Sort each half (bitonic merge of size 4). */
        CMP_ASC(a0, a2);
        CMP_ASC(a1, a3);
        CMP_ASC(a4, a6);
        CMP_ASC(a5, a7);
        CMP_ASC(a0, a1);
        CMP_ASC(a2, a3);
        CMP_ASC(a4, a5);
        CMP_ASC(a6, a7);

        p[0] = a0; p[1] = a1; p[2] = a2; p[3] = a3;
        p[4] = a4; p[5] = a5; p[6] = a6; p[7] = a7;
    }
}
