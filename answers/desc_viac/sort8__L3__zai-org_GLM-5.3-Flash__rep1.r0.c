#include <stdint.h>

static void swap_if_needed(long *x, long *y)
{
    long lo = (*x < *y) ? *x : *y;
    long hi = (*x < *y) ? *y : *x;
    *x = lo;
    *y = hi;
}

static void sort8_one(long *p)
{
    /* Optimal 19-comparator sorting network for 8 elements */
    swap_if_needed(&p[0], &p[1]);
    swap_if_needed(&p[2], &p[3]);
    swap_if_needed(&p[4], &p[5]);
    swap_if_needed(&p[6], &p[7]);

    swap_if_needed(&p[0], &p[2]);
    swap_if_needed(&p[1], &p[3]);
    swap_if_needed(&p[4], &p[6]);
    swap_if_needed(&p[5], &p[7]);

    swap_if_needed(&p[1], &p[2]);
    swap_if_needed(&p[5], &p[6]);
    swap_if_needed(&p[0], &p[4]);
    swap_if_needed(&p[3], &p[7]);

    swap_if_needed(&p[1], &p[5]);
    swap_if_needed(&p[2], &p[6]);

    swap_if_needed(&p[1], &p[4]);
    swap_if_needed(&p[3], &p[6]);

    swap_if_needed(&p[2], &p[4]);
    swap_if_needed(&p[3], &p[5]);

    swap_if_needed(&p[3], &p[4]);
}

void sort8(long n, long *a)
{
    long m = n >> 3;  /* number of groups of 8 */
    for (long g = 0; g < m; g++) {
        sort8_one(a + (g << 3));
    }
}
