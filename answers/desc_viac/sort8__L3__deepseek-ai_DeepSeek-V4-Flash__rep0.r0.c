#include <stddef.h>

void sort8(long n, long *a) {
    // Process each group of 8 elements independently
    for (long base = 0; base < n; base += 8) {
        // Insertion sort on the 8-element group
        for (long i = 1; i < 8; i++) {
            long key = a[base + i];
            long j = i - 1;
            /* Move elements of a[base..base+i-1] that are greater than key
               to one position ahead of their current position */
            while (j >= 0 && a[base + j] > key) {
                a[base + j + 1] = a[base + j];
                j = j - 1;
            }
            a[base + j + 1] = key;
        }
    }
}
