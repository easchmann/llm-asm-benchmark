/* Sort each consecutive group of 8 longs in ascending order, in place.
   Uses the optimal 19-comparator sorting network for 8 elements. */

static void cmpex(long *x, long *y)
{
    long t = *x;
    if (*y < t) {
        *x = *y;
        *y = t;
    }
}

void sort8(long n, long *a)
{
    long base;
    for (base = 0; base < n; base += 8) {
        long *p = a + base;

        /* Stage 1 */
        cmpex(&p[0], &p[1]);
        cmpex(&p[2], &p[3]);
        cmpex(&p[4], &p[5]);
        cmpex(&p[6], &p[7]);

        /* Stage 2 */
        cmpex(&p[0], &p[2]);
        cmpex(&p[1], &p[3]);
        cmpex(&p[4], &p[6]);
        cmpex(&p[5], &p[7]);

        /* Stage 3 */
        cmpex(&p[1], &p[2]);
        cmpex(&p[5], &p[6]);
        cmpex(&p[0], &p[4]);
        cmpex(&p[3], &p[7]);

        /* Stage 4 */
        cmpex(&p[1], &p[5]);
        cmpex(&p[2], &p[6]);

        /* Stage 5 */
        cmpex(&p[1], &p[4]);
        cmpex(&p[3], &p[6]);

        /* Stage 6 */
        cmpex(&p[2], &p[4]);
        cmpex(&p[3], &p[5]);

        /* Stage 7 */
        cmpex(&p[3], &p[4]);
    }
}
