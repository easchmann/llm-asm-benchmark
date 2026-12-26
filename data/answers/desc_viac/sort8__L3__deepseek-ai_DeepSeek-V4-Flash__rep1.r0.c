#include <math.h>

void sort8(long n, long *a) {
    // Sort each group of 8 elements using insertion sort
    for (long i = 0; i < n; i += 8) {
        // Insertion sort on a[i..i+7]
        for (long j = i + 1; j < i + 8; ++j) {
            long key = a[j];
            long k = j - 1;
            while (k >= i && a[k] > key) {
                a[k + 1] = a[k];
                --k;
            }
            a[k + 1] = key;
        }
    }
}
