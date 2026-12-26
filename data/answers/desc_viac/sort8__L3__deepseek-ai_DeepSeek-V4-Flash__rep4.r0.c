#include <stdint.h>

void sort8(long n, long *a) {
    long i, j, k;
    long temp;
    
    for (i = 0; i < n; i += 8) {
        // Insertion sort for a group of 8 elements
        for (j = 1; j < 8; j++) {
            temp = a[i + j];
            k = j - 1;
            while (k >= 0 && a[i + k] > temp) {
                a[i + k + 1] = a[i + k];
                k--;
            }
            a[i + k + 1] = temp;
        }
    }
}
