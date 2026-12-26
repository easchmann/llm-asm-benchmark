#include <math.h>

static void cswap(long *x, long *y)
{
    long a = *x, b = *y;
    if (a > b) { *x = b; *y = a; }
}

void sort8(long n, long *a)
{
    long g, i;

    for (g = 0; g < n; g += 8) {
        long v[8];
        const long *p = a + g;
        long *q = a + g;

        for (i = 0; i < 8; i++)
            v[i] = p[i];

        /* Batcher's 19-comparator sorting network for 8 elements */
        cswap(&v[0], &v[1]);
        cswap(&v[2], &v[3]);
        cswap(&v[4], &v[5]);
        cswap(&v[6], &v[7]);

        cswap(&v[0], &v[2]);
        cswap(&v[1], &v[3]);
        cswap(&v[4], &v[6]);
        cswap(&v[5], &v[7]);

        cswap(&v[1], &v[2]);
        cswap(&v[5], &v[6]);
        cswap(&v[0], &v[4]);
        cswap(&v[3], &v[7]);

        cswap(&v[1], &v[5]);
        cswap(&v[2], &v[6]);

        cswap(&v[1], &v[4]);
        cswap(&v[3], &v[6]);

        cswap(&v[2], &v[4]);
        cswap(&v[3], &v[5]);

        cswap(&v[3], &v[4]);

        for (i = 0; i < 8; i++)
            q[i] = v[i];
    }
}
