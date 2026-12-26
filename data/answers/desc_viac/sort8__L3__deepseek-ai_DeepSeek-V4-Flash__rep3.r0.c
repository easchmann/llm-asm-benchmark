#include <math.h>

void sort8(long n, long *a) {
    long block;
    for (block = 0; block < n; block += 8) {
        long *base = a + block;
        // Insertion sort on 8 elements (simple, no branching on size)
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
