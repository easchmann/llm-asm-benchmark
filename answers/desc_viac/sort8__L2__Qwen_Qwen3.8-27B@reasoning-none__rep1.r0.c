#include <math.h>

void sort8(long n, long *a) {
    long g;
    for (g = 0; g < n / 8; g++) {
        long *b = a + 8 * g;
        /* Sort 8 elements in place using sorting network */
        /* Use a sorting network for 8 elements */
        /* We'll use a simple approach: insertion sort on 8 elements */
        long i, j;
        for (i = 1; i < 8; i++) {
            long key = b[i];
            j = i - 1;
            while (j >= 0 && b[j] > key) {
                b[j + 1] = b[j];
                j--;
            }
            b[j + 1] = key;
        }
    }
}
