/* sort8.c
 *
 * Sorts each group of 8 consecutive elements of `a` in ascending order.
 * n is a positive multiple of 8.
 *
 * Uses the standard (optimal, 19-comparator) sorting network for 8
 * elements, applied independently to each group via compare-exchange
 * operations on longs.
 */

#include <math.h>

static void cmp_swap(long *x, long *y)
{
    if (*x > *y) {
        long t = *x;
        *x = *y;
        *y = t;
    }
}

void sort8(long n, long *a)
{
    long g;
    long groups = n / 8;

    for (g = 0; g < groups; g++) {
        long *p = a + 8 * g;

        /* Sorting network for 8 inputs (19 comparators):
         * Stage 1: 4 comparators
         */
        cmp_swap(p + 0, p + 1);
        cmp_swap(p + 2, p + 3);
        cmp_swap(p + 4, p + 5);
        cmp_swap(p + 6, p + 7);

        /* Stage 2 */
        cmp_swap(p + 0, p + 2);
        cmp_swap(p + 1, p + 3);
        cmp_swap(p + 4, p + 6);
        cmp_swap(p + 5, p + 7);

        /* Stage 3 */
        cmp_swap(p + 1, p + 2);
        cmp_swap(p + 5, p + 6);
        cmp_swap(p + 0, p + 4);
        cmp_swap(p + 3, p + 7);

        /* Stage 4 */
        cmp_swap(p + 1, p + 5);
        cmp_swap(p + 2, p + 6);

        /* Stage 5 */
        cmp_swap(p + 1, p + 4);
        cmp_swap(p + 3, p + 6);

        /* Stage 6 */
        cmp_swap(p + 2, p + 4);
        cmp_swap(p + 3, p + 5);

        /* Stage 7 */
        cmp_swap(p + 3, p + 4);
    }
}
