/* sort8.c
 *
 * Sorts each consecutive group of 8 elements of a[] into ascending order.
 *
 * Approach: a fixed sorting network for 8 elements (19 compare-exchanges,
 * valid for any 8-element input) is applied to each group in turn. This
 * gives a branch-free, constant-work per group worst case.
 */

void sort8(long n, long *a)
{
    long g;
    for (g = 0; g < n; g += 8) {
        long *p = a + g;
        long t;

        /* Sorting network for 8 elements (depth 6, 19 comparators). */

        /* Layer 1 */
        if (p[0] > p[1]) { t = p[0]; p[0] = p[1]; p[1] = t; }
        if (p[2] > p[3]) { t = p[2]; p[2] = p[3]; p[3] = t; }
        if (p[4] > p[5]) { t = p[4]; p[4] = p[5]; p[5] = t; }
        if (p[6] > p[7]) { t = p[6]; p[6] = p[7]; p[7] = t; }

        /* Layer 2 */
        if (p[0] > p[2]) { t = p[0]; p[0] = p[2]; p[2] = t; }
        if (p[1] > p[3]) { t = p[1]; p[1] = p[3]; p[3] = t; }
        if (p[4] > p[6]) { t = p[4]; p[4] = p[6]; p[6] = t; }
        if (p[5] > p[7]) { t = p[5]; p[5] = p[7]; p[7] = t; }

        /* Layer 3 */
        if (p[1] > p[2]) { t = p[1]; p[1] = p[2]; p[2] = t; }
        if (p[5] > p[6]) { t = p[5]; p[5] = p[6]; p[6] = t; }
        if (p[0] > p[4]) { t = p[0]; p[0] = p[4]; p[4] = t; }
        if (p[3] > p[7]) { t = p[3]; p[3] = p[7]; p[7] = t; }

        /* Layer 4 */
        if (p[1] > p[5]) { t = p[1]; p[1] = p[5]; p[5] = t; }
        if (p[2] > p[6]) { t = p[2]; p[2] = p[6]; p[6] = t; }

        /* Layer 5 */
        if (p[1] > p[4]) { t = p[1]; p[1] = p[4]; p[4] = t; }
        if (p[3] > p[6]) { t = p[3]; p[3] = p[6]; p[6] = t; }

        /* Layer 6 */
        if (p[2] > p[4]) { t = p[2]; p[2] = p[4]; p[4] = t; }
        if (p[3] > p[5]) { t = p[3]; p[3] = p[5]; p[5] = t; }

        /* Layer 7 */
        if (p[3] > p[4]) { t = p[3]; p[3] = p[4]; p[4] = t; }
    }
}
