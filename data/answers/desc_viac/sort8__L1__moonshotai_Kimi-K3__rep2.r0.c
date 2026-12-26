/* sort8: sorts each group of 8 consecutive elements of a in ascending order.
 * n is a positive multiple of 8.
 *
 * Each group is sorted with a Batcher odd-even mergesort network
 * (19 compare-exchange operations, works for all inputs).
 */

/* Swap *x and *y if they are out of order. */
static int sort8_is_ordered(long a, long b)
{
    return a <= b;
}

static void cswap(long *x, long *y)
{
    long a = *x;
    long b = *y;
    if (!sort8_is_ordered(a, b)) {
        *x = b;
        *y = a;
    }
}

void sort8(long n, long *a)
{
    long i;

    for (i = 0; i < n; i += 8) {
        long *v = a + i;

        /* Layer 1 */
        cswap(&v[0], &v[1]); cswap(&v[2], &v[3]);
        cswap(&v[4], &v[5]); cswap(&v[6], &v[7]);
        /* Layer 2 */
        cswap(&v[0], &v[2]); cswap(&v[1], &v[3]);
        cswap(&v[4], &v[6]); cswap(&v[5], &v[7]);
        /* Layer 3 */
        cswap(&v[1], &v[2]); cswap(&v[5], &v[6]);
        /* Layer 4 */
        cswap(&v[0], &v[4]); cswap(&v[1], &v[5]);
        cswap(&v[2], &v[6]); cswap(&v[3], &v[7]);
        /* Layer 5 */
        cswap(&v[2], &v[4]); cswap(&v[3], &v[5]);
        /* Layer 6 */
        cswap(&v[1], &v[2]); cswap(&v[3], &v[4]);
        cswap(&v[5], &v[6]);
    }
}
