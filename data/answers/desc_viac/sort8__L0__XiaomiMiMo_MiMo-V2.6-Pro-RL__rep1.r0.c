/*
 * sort8.c
 *
 * Sorts groups of 8 consecutive 64-bit signed longs in place using the
 * fixed 19-comparator sorting network:
 *
 *   (0,1) (2,3) (4,5) (6,7)  (0,2) (1,3) (4,6) (5,7)  (1,2) (5,6)
 *   (0,4) (3,7)  (1,5) (2,6)  (1,4) (3,6)  (2,4) (3,5)  (3,4)
 *
 * The comparators are applied in exactly that order to each block of 8.
 * Each element is loaded once into a scalar, all 19 compare-exchange steps
 * are performed on registers (no memory traffic in the middle), and the 8
 * result values are written back once.
 */

void sort8(long n, long *a)
{
    /* compare-and-swap two scalar variables: (u,v) <- (min,max) */
#define CMPXCHG(u, v)                 \
    do {                              \
        long t0 = (u), t1 = (v);      \
        (u) = t0 < t1 ? t0 : t1;      \
        (v) = t0 < t1 ? t1 : t0;      \
    } while (0)

    for (long g = 0; g < n; g += 8) {
        long *p = a + g;

        long x0 = p[0], x1 = p[1], x2 = p[2], x3 = p[3];
        long x4 = p[4], x5 = p[5], x6 = p[6], x7 = p[7];

        CMPXCHG(x0, x1);
        CMPXCHG(x2, x3);
        CMPXCHG(x4, x5);
        CMPXCHG(x6, x7);
        CMPXCHG(x0, x2);
        CMPXCHG(x1, x3);
        CMPXCHG(x4, x6);
        CMPXCHG(x5, x7);
        CMPXCHG(x1, x2);
        CMPXCHG(x5, x6);
        CMPXCHG(x0, x4);
        CMPXCHG(x3, x7);
        CMPXCHG(x1, x5);
        CMPXCHG(x2, x6);
        CMPXCHG(x1, x4);
        CMPXCHG(x3, x6);
        CMPXCHG(x2, x4);
        CMPXCHG(x3, x5);
        CMPXCHG(x3, x4);

        p[0] = x0; p[1] = x1; p[2] = x2; p[3] = x3;
        p[4] = x4; p[5] = x5; p[6] = x6; p[7] = x7;
    }

#undef CMPXCHG
}
