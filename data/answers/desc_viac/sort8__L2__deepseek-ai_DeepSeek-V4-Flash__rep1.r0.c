```c
#include <stdint.h>

void sort8(long n, long *a) {
    for (long g = 0; g < n; g += 8) {
        long *base = a + g;
        
        // Insertion sort for 8 elements (guaranteed small, branch-friendly)
        for (long i = 1; i < 8; i++) {
            long key = base[i];
            long j = i - 1;
            while (j >= 0 && base[j] > key) {
                base[j + 1] = base[j];
                j--;
            }
            base[j + 1] = key;
        }
    }
}
