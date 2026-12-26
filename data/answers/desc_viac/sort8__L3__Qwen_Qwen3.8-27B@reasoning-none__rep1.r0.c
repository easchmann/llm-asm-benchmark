#include <math.h>

void sort8(long n, long *a) {
    /* Sort each consecutive group of 8 elements into ascending order. */
    for (long i = 0; i < n; i += 8) {
        /* Use a simple insertion sort on the 8 elements starting at a[i]. */
        for (long j = i + 1; j < i + 8; j++) {
            long key = a[j];
            long k = j - 1;
            while (k >= i && a[k] > key) {
                a[k + 1] = a[k];
                k--;
            }
            a[k + 1] = key;
        }
    }
}
