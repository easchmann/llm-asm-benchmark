/*
 * sort8.c
 *
 * In-place sorting of an array of 64-bit signed longs, one group of 8
 * elements at a time, using the fixed 19-comparator sorting network NET
 * given in the specification:
 *
 *   index  0.. 3 : (0,1) (2,3) (4,5) (6,7)
 *   index  4.. 7 : (0,2) (1,3) (4,6) (5,7)
 *   index  8.. 9 : (1,2) (5,6)
 *   index 10..13 : (0,4) (3,7) (1,5) (2,6)
 *   index 14..17 : (1,4) (3,6) (2,4) (3,5)
 *   index 18     : (3,4)
 *
 * The comparators are unrolled and kept in registers instead of going
 * through the v array after every step, which removes 2*19 memory
 * accesses per group of 8 elements.  The semantics are identical to the
 * reference loops.
 *
 * Plain C11, no headers, no inline assembly, no SIMD intrinsics.
 */

/*
 * Compare-exchange: after it, (x) <= (y).  It is a macro so that both
 * operands stay in plain variables/registers; the temporaries are
 * scoped inside a do/while block, so the macro can be reused freely.
 */
#define SORT8_MINMAX(x, y)              \
    do {                                \
        long s8_lo = (x);               \
        long s8_hi = (y);               \
        if (s8_lo > s8_hi) {            \
            (x) = s8_hi;                \
            (y) = s8_lo;                \
        }                               \
    } while (0)

#define SORT8_NET8(v)                   \
    do {                                \
        long *s8_v = (v);               \
        long x0 = s8_v[0];              \
        long x1 = s8_v[1];              \
        long x2 = s8_v[2];              \
        long x3 = s8_v[3];              \
        long x4 = s8_v[4];              \
        long x5 = s8_v[5];              \
        long x6 = s8_v[6];              \
        long x7 = s8_v[7];              \
        SORT8_MINMAX(x0, x1);           \
        SORT8_MINMAX(x2, x3);           \
        SORT8_MINMAX(x4, x5);           \
        SORT8_MINMAX(x6, x7);           \
        SORT8_MINMAX(x0, x2);           \
        SORT8_MINMAX(x1, x3);           \
        SORT8_MINMAX(x4, x6);           \
        SORT8_MINMAX(x5, x7);           \
        SORT8_MINMAX(x1, x2);           \
        SORT8_MINMAX(x5, x6);           \
        SORT8_MINMAX(x0, x4);           \
        SORT8_MINMAX(x3, x7);           \
        SORT8_MINMAX(x1, x5);           \
        SORT8_MINMAX(x2, x6);           \
        SORT8_MINMAX(x1, x4);           \
        SORT8_MINMAX(x3, x6);           \
        SORT8_MINMAX(x2, x4);           \
        SORT8_MINMAX(x3, x5);           \
        SORT8_MINMAX(x3, x4);           \
        s8_v[0] = x0;                   \
        s8_v[1] = x1;                   \
        s8_v[2] = x2;                   \
        s8_v[3] = x3;                   \
        s8_v[4] = x4;                   \
        s8_v[5] = x5;                   \
        s8_v[6] = x6;                   \
        s8_v[7] = x7;                   \
    } while (0)

/*
 * Sort every block of 8 consecutive elements of a[0 .. n-1] in place.
 * n is a positive multiple of 8 (a non-positive or non-multiple n simply
 * makes the loop body never execute).
 */
void sort8(long n, long *a)
{
    long g;

    for (g = 0; g < n; g += 8) {
        SORT8_NET8(a + g);
    }
}
