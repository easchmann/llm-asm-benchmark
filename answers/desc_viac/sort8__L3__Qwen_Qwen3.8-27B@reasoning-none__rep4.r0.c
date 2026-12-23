#include <stdlib.h>

void sort8(long n, long *a) {
    for (long i = 0; i < n; i += 8) {
        long *b = a + i;
        /* Sort b[0..7] using insertion sort */
        for (long j = 1; j < 8; j++) {
            long key = b[j];
            long k = j - 1;
            while (k >= 0 && b[k] > key) {
                b[k + 1] = b[k];
                k--;
            }
            b[k + 1] = key;
        }
    }
}
