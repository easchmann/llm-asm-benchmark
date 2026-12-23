/* sort8.c
 *
 * Sorts each consecutive group of 8 elements of a[] into ascending order.
 *
 * Uses a fixed compare-exchange sorting network per group of 8 (Batcher's
 * odd-even mergesort network for 8 inputs, 23 comparators), which is
 * branch-friendly and generates conditional moves with gcc on x86-64.
 */

#include <math.h>

void sort8(long n, long *a)
{
    long g;

    /* Per-group compare-exchange macro: */
#define CMP(p, i, j)                                                     \
    do {                                                                 \
        long lo_ = (p)[i] < (p)[j] ? (p)[i] : (p)[j];                     \
        long hi_ = (p)[i] < (p)[j] ? (p)[j] : (p)[i];                     \
        (p)[i] = lo_;                                                    \
        (p)[j] = hi_;                                                    \
    } while (0)

    for (g = 0; g + 8 <= n; g += 8) {
        long *p = a + g;

        /* Sort the two halves of length 4 first. */
        CMP(p, 0, 1);
        CMP(p, 2, 3);
        CMP(p, 4, 5);
        CMP(p, 6, 7);
        CMP(p, 0, 2);
        CMP(p, 1, 3);
        CMP(p, 4, 6);
        CMP(p, 5, 7);
        CMP(p, 1, 2);
        CMP(p, 5, 6);

        /* Odd-even merge of the two sorted halves:
         * positions 0..3 hold one sorted list, 4..7 the other. */

        /* Pairwise compare-exchange (0,4),(1,5),(2,6),(3,7). */
        CMP(p, 0, 4);
        CMP(p, 1, 5);
        CMP(p, 2, 6);
        CMP(p, 3, 7);

        /* Merge the even-indexed subsequence {0,2,4,6}. */
        CMP(p, 0, 2);
        CMP(p, 4, 6);
        CMP(p, 2, 4);

        /* Merge the odd-indexed subsequence {1,3,5,7}. */
        CMP(p, 1, 3);
        CMP(p, 5, 7);
        CMP(p, 3, 5);

        /* Final cleanup of interleaving. */
        CMP(p, 1, 2);
        CMP(p, 3, 4);
        CMP(p, 5, 6);
    }

#undef CMP
}
