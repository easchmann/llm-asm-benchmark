#include <math.h>

void sort8(long n, long *a) {
    for (long i = 0; i < n; i += 8) {
        long *g = a + i;
        /* Simple insertion sort on 8 elements */
        for (long j = 1; j < 8; j++) {
            long key = g[j];
            long k = j - 1;
            while (k >= 0 && g[k] > key) {
                g[k + 1] = g[k];
                k--;
            }
            g[k + 1] = key;
        }
    }
}
