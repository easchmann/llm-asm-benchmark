/* Transformed-C control for sort8: the same 19-step sorting network as ref.c, written branch free (each
   compare-exchange as min/max of two locals held in registers), one group of 8 at a time. No intrinsics. */
#define CX(a, b)                                  \
    do {                                          \
        long lo_ = a < b ? a : b, hi_ = a < b ? b : a; \
        a = lo_;                                  \
        b = hi_;                                  \
    } while (0)

void ref_sort8(long n, long *restrict a)
{
    for (long g = 0; g < n; g += 8) {
        long *v = a + g;
        long v0 = v[0], v1 = v[1], v2 = v[2], v3 = v[3], v4 = v[4], v5 = v[5], v6 = v[6], v7 = v[7];
        CX(v0, v1); CX(v2, v3); CX(v4, v5); CX(v6, v7);
        CX(v0, v2); CX(v1, v3); CX(v4, v6); CX(v5, v7);
        CX(v1, v2); CX(v5, v6);
        CX(v0, v4); CX(v3, v7);
        CX(v1, v5); CX(v2, v6);
        CX(v1, v4); CX(v3, v6);
        CX(v2, v4); CX(v3, v5);
        CX(v3, v4);
        v[0] = v0; v[1] = v1; v[2] = v2; v[3] = v3; v[4] = v4; v[5] = v5; v[6] = v6; v[7] = v7;
    }
}
