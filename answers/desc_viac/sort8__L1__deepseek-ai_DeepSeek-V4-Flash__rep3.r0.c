#include <math.h>

void sort8(long n, long *a) {
    // Process each group of 8 elements
    for (long g = 0; g < n/8; ++g) {
        long *base = a + 8*g;
        
        // Simple insertion sort for 8 elements
        // We'll sort base[0..7]
        for (long i = 1; i < 8; ++i) {
            long key = base[i];
            long j = i - 1;
            while (j >= 0 && base[j] > key) {
                base[j+1] = base[j];
                --j;
            }
            base[j+1] = key;
        }
    }
}
