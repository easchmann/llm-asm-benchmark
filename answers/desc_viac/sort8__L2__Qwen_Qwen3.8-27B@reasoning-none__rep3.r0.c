#include <math.h>

void sort8(long n, long *a) {
    for (long g = 0; g < n / 8; g++) {
        long *b = a + 8 * g;
        /* Sort b[0..7] in place using a simple approach:
         * Do a full sort network or just use simple comparisons.
         * We'll do a simple insertion sort on 8 elements.
         */
        for (long i = 1; i < 8; i++) {
            long key = b[i];
            long j = i - 1;
            while (j >= 0 && b[j] > key) {
                b[j + 1] = b[j];
                j--;
            }
            b[j + 1] = key;
        }
    }
}
