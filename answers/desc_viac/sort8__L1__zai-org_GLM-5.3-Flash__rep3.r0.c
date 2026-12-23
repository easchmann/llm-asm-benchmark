#include <stdint.h>

/*
 * Sorting network for 8 elements: 19 compare-exchange operations.
 * Applied independently to each group of 8 consecutive elements.
 */

/* In-place compare-exchange: order a[i], a[j] ascending */
static void cexch8(long *a, long i, long j)
{
    long x = a[i];
    long y = a[j];
    if (x > y) {
        a[i] = y;
        a[j] = x;
    }
}

/* Sort the 8 elements starting at p using an optimal sorting network */
static void sort_group8(long *p)
{
    /* Stage 1 */
    cexch8(p, 0, 1);
    cexch8(p, 2, 3);
    cexch8(p, 4, 5);
    cexch8(p, 6, 7);

    /* Stage 2 */
    cexch8(p, 0, 2);
    cexch8(p, 1, 3);
    cexch8(p, 4, 6);
    cexch8(p, 5, 7);

    /* Stage 3 */
    cexch8(p, 1, 2);
    cexch8(p, 5, 6);
    cexch8(p, 0, 4);
    cexch8(p, 3, 7);

    /* Stage 4 */
    cexch8(p, 1, 5);
    cexch8(p, 2, 6);

    /* Stage 5 */
    cexch8(p, 1, 4);
    cexch8(p, 3, 6);

    /* Stage 6 */
    cexch8(p, 2, 4);
    cexch8(p, 3, 5);

    /* Stage 7 */
    cexch8(p, 3, 4);
}

void sort8(long n, long *a)
{
    long g;
    for (g = 0; g < n; g += 8) {
        sort_group8(a + g);
    }
}
