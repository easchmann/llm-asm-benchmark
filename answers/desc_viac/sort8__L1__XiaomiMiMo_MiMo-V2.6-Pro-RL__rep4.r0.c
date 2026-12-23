/* sort8.c
 *
 * Sorts every group of 8 consecutive signed 64-bit elements in place.
 *   for each g = 0, 8, 16, ... : sort a[8g] .. a[8g+7] ascending
 * n is a positive multiple of 8.
 *
 * Implementation: one 19-comparator, branch-free sorting network per
 * block of 8 elements (Batcher's odd-even mergesort for N = 8).
 * All values are kept in registers between the loads and the stores,
 * and the conditional expressions below compile to branchless cmovs.
 */

/* min/max compare-exchange of two scalar lvalues */
#define CMPX(p, q)                                    \
    do {                                              \
        long cx_t0 = (p), cx_t1 = (q);                \
        (p) = (cx_t0 < cx_t1) ? cx_t0 : cx_t1;        \
        (q) = (cx_t0 < cx_t1) ? cx_t1 : cx_t0;        \
    } while (0)

void sort8(long n, long *a)
{
    long g;

    for (g = 0; g < n; g += 8) {

        long x0 = a[g + 0], x1 = a[g + 1], x2 = a[g + 2], x3 = a[g + 3];
        long x4 = a[g + 4], x5 = a[g + 5], x6 = a[g + 6], x7 = a[g + 7];

        /* sort x0..x3  (5 comparators) */
        CMPX(x0, x1); CMPX(x2, x3);
        CMPX(x0, x2); CMPX(x1, x3);
        CMPX(x1, x2);

        /* sort x4..x7  (5 comparators) */
        CMPX(x4, x5); CMPX(x6, x7);
        CMPX(x4, x6); CMPX(x5, x7);
        CMPX(x5, x6);

        /* odd-even merge of the two sorted quadruples (9 comparators) */

        /* merge of the even-indexed elements {x0,x2} and {x4,x6}
           -> E = [x0, x4, x2, x6] sorted */
        CMPX(x2, x6);          /* r = sorted(x2, x6) */
        CMPX(x0, x4);          /* s = sorted(x0, x4) */
        CMPX(x4, x2);          /* mix s[1] with r[0] */

        /* merge of the odd-indexed elements {x1,x3} and {x5,x7}
           -> O = [x1, x5, x3, x7] sorted */
        CMPX(x3, x7);          /* r' = sorted(x3, x7) */
        CMPX(x1, x5);          /* s' = sorted(x1, x5) */
        CMPX(x5, x3);          /* mix s'[1] with r'[0] */

        /* interleave E and O  (3 comparators) */
        CMPX(x4, x1);          /* min(E1,O0) -> x4,  max -> x1 */
        CMPX(x2, x5);          /* min(E2,O1) -> x2,  max -> x5 */
        CMPX(x6, x3);          /* min(E3,O2) -> x6,  max -> x3 */

        a[g + 0] = x0;
        a[g + 1] = x4;
        a[g + 2] = x1;
        a[g + 3] = x2;
        a[g + 4] = x5;
        a[g + 5] = x6;
        a[g + 6] = x3;
        a[g + 7] = x7;
    }
}
