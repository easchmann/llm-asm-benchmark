#include <stddef.h>

void sort8(long n, long *a) {
    // Process each group of 8 elements independently
    for (long group_start = 0; group_start < n; group_start += 8) {
        // Simple insertion sort on the 8-element group
        for (long i = group_start + 1; i < group_start + 8; ++i) {
            long key = a[i];
            long j = i - 1;
            while (j >= group_start && a[j] > key) {
                a[j + 1] = a[j];
                --j;
            }
            a[j + 1] = key;
        }
    }
}
