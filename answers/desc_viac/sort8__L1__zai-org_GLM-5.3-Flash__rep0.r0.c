#include <math.h>

/* Compare-exchange: ensures *x <= *y afterwards. */
static void ce(long *x, long *y)
{
    if (*x > *y) {
        long t = *x;
        *x = *y;
        *y = t;
    }
}

/*
 * Sorts each group of 8 consecutive elements into ascending order.
 * Uses the classic 19-comparator optimal sorting network for 8 inputs.
 */
void sort8(long n, long *a)
{
    long g;
    for (g = 0; g < n; g += 8) {
        long *p = a + g;
        ce(&p[0], &p[1]);
        ce(&p[2], &p[3]);
        ce(&p[4], &p[5]);
        ce(&p[6], &p[7]);

        ce(&p[0], &p[2]);
        ce(&p[1], &p[3]);
        ce(&p[4], &p[6]);
        ce(&p[5], &p[7]);

        ce(&p[1], &p[2]);
        ce(&p[5], &p[6]);

        ce(&p[0], &p[4]);
        ce(&p[3], &p[7]);

        ce(&p[1], &p[5]);
        ce(&p[2], &p[6]);

        ce(&p[1], &p[4]);
        ce(&p[3], &p[6]);

        ce(&p[2], &p[4]);
        ce(&p[3], &p[5]);

        ce(&p[3], &p[4]);
    }
}
