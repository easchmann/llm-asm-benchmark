#include <math.h>

void sort8(long n, long *a) {
    long num_groups = n / 8;
    for (long g = 0; g < num_groups; g++) {
        long *p = a + g * 8;
        // Sort 8 elements using simple insertion sort
        for (long i = 1; i < 8; i++) {
            long key = p[i];
            long j = i - 1;
            while (j >= 0 && p[j] > key) {
                p[j + 1] = p[j];
                j--;
            }
            p[j + 1] = key;
        }
    }
}
