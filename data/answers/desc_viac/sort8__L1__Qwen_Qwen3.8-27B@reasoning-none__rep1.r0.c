#include <math.h>

void sort8(long n, long *a) {
    long g;
    for (g = 0; g < n / 8; g++) {
        long base = g * 8;
        long tmp[8];
        long i;
        for (i = 0; i < 8; i++) {
            tmp[i] = a[base + i];
        }
        /* Sort the 8 elements using a simple sorting network or insertion sort */
        /* Use insertion sort for the small array of 8 elements */
        int j, k;
        for (j = 1; j < 8; j++) {
            long key = tmp[j];
            k = j - 1;
            while (k >= 0 && tmp[k] > key) {
                tmp[k + 1] = tmp[k];
                k--;
            }
            tmp[k + 1] = key;
        }
        for (i = 0; i < 8; i++) {
            a[base + i] = tmp[i];
        }
    }
}
