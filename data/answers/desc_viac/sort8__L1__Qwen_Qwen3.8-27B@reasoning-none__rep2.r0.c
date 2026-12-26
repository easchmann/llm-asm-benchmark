#include <stdlib.h>

void sort8(long n, long *a) {
    long num_groups = n / 8;
    
    for (long g = 0; g < num_groups; g++) {
        long *group = a + g * 8;
        
        // Simple insertion sort for the 8 elements
        for (long i = 1; i < 8; i++) {
            long key = group[i];
            long j = i - 1;
            while (j >= 0 && group[j] > key) {
                group[j + 1] = group[j];
                j--;
            }
            group[j + 1] = key;
        }
    }
}
