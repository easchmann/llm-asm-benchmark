/* sort8: sorts the array in place, 8 elements at a time, using a fixed
   sorting network of 19 compare-exchange operations per 8-element group.
   Branchless min/max (which gcc lowers to cmov/select) is faster than the
   naive conditional store, and keeping the 8 lanes in locals lets the
   compiler keep them in registers for the whole network. */

void sort8(long n, long *a)
{
    for (long g = 0; g < n; g += 8) {
        long *v = a + g;

        /* Load the 8 lanes into locals. */
        long x0 = v[0], x1 = v[1], x2 = v[2], x3 = v[3];
        long x4 = v[4], x5 = v[5], x6 = v[6], x7 = v[7];

        /* CEX (unconditional, branchless): x[p] = min, x[q] = max. */
#define CEX(p, q)                          \
        do {                               \
            long *pp = &x##p, *qq = &x##q; \
            long u = *pp, t = *qq;         \
            long mn = u < t ? u : t;       \
            long mx = u < t ? t : u;       \
            *pp = mn;                      \
            *qq = mx;                      \
        } while (0)

        /* The 19-comparator sorting network for 8 inputs. */
        CEX(0, 1);
        CEX(2, 3);
        CEX(4, 5);
        CEX(6, 7);
        CEX(0, 2);
        CEX(1, 3);
        CEX(4, 6);
        CEX(5, 7);
        CEX(1, 2);
        CEX(5, 6);
        CEX(0, 4);
        CEX(3, 7);
        CEX(1, 5);
        CEX(2, 6);
        CEX(1, 4);
        CEX(3, 6);
        CEX(2, 4);
        CEX(3, 5);
        CEX(3, 4);

#undef CEX

        /* Store the sorted lanes back. */
        v[0] = x0; v[1] = x1; v[2] = x2; v[3] = x3;
        v[4] = x4; v[5] = x5; v[6] = x6; v[7] = x7;
    }
}
