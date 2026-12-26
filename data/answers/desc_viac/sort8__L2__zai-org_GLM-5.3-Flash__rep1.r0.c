static void sort2(long *a, long *b)
{
    long x = *a, y = *b;
    long lo = (x < y) ? x : y;
    long hi = (x < y) ? y : x;
    *a = lo;
    *b = hi;
}

void sort8(long n, long *a)
{
    long g;
    for (g = 0; g < n; g += 8) {
        long *p = a + g;
        /* Sorting network for 8 elements (Batcher / optimal network), ascending. */
        sort2(&p[0], &p[1]);
        sort2(&p[2], &p[3]);
        sort2(&p[4], &p[5]);
        sort2(&p[6], &p[7]);

        sort2(&p[0], &p[2]);
        sort2(&p[1], &p[3]);
        sort2(&p[4], &p[6]);
        sort2(&p[5], &p[7]);

        sort2(&p[1], &p[2]);
        sort2(&p[5], &p[6]);

        sort2(&p[0], &p[4]);
        sort2(&p[3], &p[7]);

        sort2(&p[1], &p[5]);
        sort2(&p[2], &p[6]);

        sort2(&p[1], &p[4]);
        sort2(&p[3], &p[6]);

        sort2(&p[2], &p[4]);
        sort2(&p[3], &p[5]);

        sort2(&p[3], &p[4]);
    }
}
