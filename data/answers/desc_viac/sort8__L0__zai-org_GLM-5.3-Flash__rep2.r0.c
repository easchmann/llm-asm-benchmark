#include <stddef.h>

void sort8(long n, long *a) {
    static const int NET[19][2] = {
        {0, 1}, {2, 3}, {4, 5}, {6, 7}, {0, 2}, {1, 3}, {4, 6}, {5, 7}, {1, 2}, {5, 6},
        {0, 4}, {3, 7}, {1, 5}, {2, 6}, {1, 4}, {3, 6}, {2, 4}, {3, 5}, {3, 4},
    };

    for (long g = 0; g < n; g += 8) {
        /* Work on a local copy so the compiler can keep all eight
           values in registers across the whole network. */
        long v[8];
        v[0] = a[g + 0];
        v[1] = a[g + 1];
        v[2] = a[g + 2];
        v[3] = a[g + 3];
        v[4] = a[g + 4];
        v[5] = a[g + 5];
        v[6] = a[g + 6];
        v[7] = a[g + 7];

        for (int c = 0; c < 19; c++) {
            int i0 = NET[c][0];
            int i1 = NET[c][1];
            long lo = v[i0];
            long hi = v[i1];
            if (lo > hi) {
                v[i0] = hi;
                v[i1] = lo;
            }
        }

        a[g + 0] = v[0];
        a[g + 1] = v[1];
        a[g + 2] = v[2];
        a[g + 3] = v[3];
        a[g + 4] = v[4];
        a[g + 5] = v[5];
        a[g + 6] = v[6];
        a[g + 7] = v[7];
    }
}
