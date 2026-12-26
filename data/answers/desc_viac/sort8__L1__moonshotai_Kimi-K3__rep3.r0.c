/*
 * sort8: sort each consecutive group of 8 longs into ascending order,
 * in place.  n is a positive multiple of 8.
 *
 * Each group is sorted with a fixed 19-comparator sorting network
 * (Batcher's odd-even mergesort network for 8 inputs), which needs
 * no data-dependent loop control and touches only the 8 elements
 * of the current group.
 */

#define SORT8_CMP(p, i, j)                     \
    do {                                       \
        long x_ = (p)[i];                      \
        long y_ = (p)[j];                      \
        if (x_ > y_) {                         \
            (p)[i] = y_;                       \
            (p)[j] = x_;                       \
        }                                      \
    } while (0)

void sort8(long n, long *a)
{
    long g;

    for (g = 0; g < n; g += 8) {
        long *p = a + g;

        /* Stage 1: sort four pairs. */
        SORT8_CMP(p, 0, 1);
        SORT8_CMP(p, 2, 3);
        SORT8_CMP(p, 4, 5);
        SORT8_CMP(p, 6, 7);

        /* Stage 2: merge pairs into two sorted runs of 4. */
        SORT8_CMP(p, 0, 2);
        SORT8_CMP(p, 1, 3);
        SORT8_CMP(p, 4, 6);
        SORT8_CMP(p, 5, 7);
        SORT8_CMP(p, 1, 2);
        SORT8_CMP(p, 5, 6);

        /* Stage 3: merge the two runs of 4 into a sorted run of 8. */
        SORT8_CMP(p, 0, 4);
        SORT8_CMP(p, 1, 5);
        SORT8_CMP(p, 2, 6);
        SORT8_CMP(p, 3, 7);
        SORT8_CMP(p, 2, 4);
        SORT8_CMP(p, 3, 5);
        SORT8_CMP(p, 1, 2);
        SORT8_CMP(p, 3, 4);
        SORT8_CMP(p, 5, 6);
    }
}
