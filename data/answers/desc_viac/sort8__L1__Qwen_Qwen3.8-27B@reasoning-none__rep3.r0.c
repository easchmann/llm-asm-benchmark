#include <math.h>

void sort8(long n, long *a) {
    for (long base = 0; base < n; base += 8) {
        long *g = a + base;
        /* Sort 8 elements in place using insertion sort */
        for (long i = 1; i < 8; i++) {
            long key = g[i];
            long j = i - 1;
            while (j >= 0 && g[j] > key) {
                g[j + 1] = g[j];
                j--;
            }
            g[j + 1] = key;
        }
    }
}
