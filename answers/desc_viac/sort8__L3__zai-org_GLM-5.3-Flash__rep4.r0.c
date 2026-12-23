/* Sort each consecutive group of 8 elements of a into ascending order, in place.
   Uses the classic 19-comparator sorting network for 8 elements. */

static void cex(long *p, long i, long j)
{
    long x = p[i];
    long y = p[j];
    if (y < x) {
        p[i] = y;
        p[j] = x;
    }
}

void sort8(long n, long *a)
{
    for (long base = 0; base < n; base += 8) {
        long *p = a + base;

        /* Stage 1 */
        cex(p, 0, 1);
        cex(p, 2, 3);
        cex(p, 4, 5);
        cex(p, 6, 7);

        /* Stage 2 */
        cex(p, 0, 2);
        cex(p, 1, 3);
        cex(p, 4, 6);
        cex(p, 5, 7);

        /* Stage 3 */
        cex(p, 1, 2);
        cex(p, 5, 6);
        cex(p, 0, 4);
        cex(p, 3, 7);

        /* Stage 4 */
        cex(p, 1, 5);
        cex(p, 2, 6);

        /* Stage 5 */
        cex(p, 1, 4);
        cex(p, 3, 6);

        /* Stage 6 */
        cex(p, 2, 4);
        cex(p, 3, 5);

        /* Stage 7 */
        cex(p, 3, 4);
    }
}
