/* sort8.c
 *
 * void sort8(long n, long *a);
 *
 * n is a positive multiple of 8. The block a[0 .. n-1] is permuted in place
 * so that every consecutive group of eight elements
 *     a[8g], a[8g+1], ..., a[8g+7]      (0 <= g < n/8)
 * is sorted in non-decreasing order.
 *
 * Each group of eight is sorted with an optimal 19-comparator sorting
 * network.  Every comparator is a branch-free min/max exchange implemented
 * with two ternaries (compiled to conditional moves), so the running time is
 * fully deterministic regardless of the data.  The network is
 *
 *   (0,1)(2,3)(4,5)(6,7)
 *   (0,2)(1,3)(4,6)(5,7)
 *   (1,2)(5,6)(0,4)(3,7)
 *   (1,5)(2,6)
 *   (1,4)(3,6)
 *   (2,4)(3,5)
 *   (3,4)
 *
 * which sorts by the 0-1 principle.  The eight values of a group are held in
 * scalars (so the compiler keeps them in registers) and written back at the
 * end of the group.
 *
 * No library facilities are used; only plain C11.
 */

/* In-place compare-exchange of two lvalues: (X) <= (Y) afterwards.
 * Uses only relational comparisons, so no arithmetic overflow is possible.
 */
#define EXCHANGE(X, Y)                          \
    do {                                        \
        long e_t_ = (X);                        \
        long e_u_ = (Y);                        \
        long e_lo_ = e_t_ < e_u_ ? e_t_ : e_u_; \
        long e_hi_ = e_t_ < e_u_ ? e_u_ : e_t_; \
        (X) = e_lo_;                            \
        (Y) = e_hi_;                            \
    } while (0)

void sort8(long n, long *a)
{
    long *p = a;
    long *end = a + n;

    while (p < end) {
        long x0 = p[0], x1 = p[1], x2 = p[2], x3 = p[3];
        long x4 = p[4], x5 = p[5], x6 = p[6], x7 = p[7];

        /* stage 1 */
        EXCHANGE(x0, x1); EXCHANGE(x2, x3);
        EXCHANGE(x4, x5); EXCHANGE(x6, x7);
        /* stage 2 */
        EXCHANGE(x0, x2); EXCHANGE(x1, x3);
        EXCHANGE(x4, x6); EXCHANGE(x5, x7);
        /* stage 3 */
        EXCHANGE(x1, x2); EXCHANGE(x5, x6);
        EXCHANGE(x0, x4); EXCHANGE(x3, x7);
        /* stage 4 */
        EXCHANGE(x1, x5); EXCHANGE(x2, x6);
        /* stage 5 */
        EXCHANGE(x1, x4); EXCHANGE(x3, x6);
        /* stage 6 */
        EXCHANGE(x2, x4); EXCHANGE(x3, x5);
        /* stage 7 */
        EXCHANGE(x3, x4);

        p[0] = x0; p[1] = x1; p[2] = x2; p[3] = x3;
        p[4] = x4; p[5] = x5; p[6] = x6; p[7] = x7;

        p += 8;
    }
}
