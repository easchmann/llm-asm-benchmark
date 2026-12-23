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

void sort8(long n, long *a)
{
    long g;
    long groups = n / 8;

    for (g = 0; g < groups; g++) {
        long *p = a + 8 * g;

        /* Sorting network for 8 inputs:
         * Stage 1: 4 comparators
         */
        stage(0, 1, p);
        stage(2, 3, p);
        stage(4, 5, p);
        stage(6, 7, p);

        /* Stage 2 */
        stage(0, 2, p);
        stage(1, 3, p);
        stage(4, 6, p);
        stage(5, 7, p);

        /* Stage 3 */
        stage(1, 2, p);
        stage(5, 6, p);
        stage(0, 4, p);
        stage(3, 7, p);

        /* Stage 4 */
        stage(1, 5, p);
        stage(2, 6, p);

        /* Stage 5 */
        stage(1, 4, p);
        stage(3, 6, p);

        /* Stage 6 */
        stage(2, 4, p);
        stage(3, 5, p);

        /* Stage 7 */
        stage(3, 4, p);
    }
}
