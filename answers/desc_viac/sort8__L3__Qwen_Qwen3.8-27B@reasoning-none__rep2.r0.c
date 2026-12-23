#include <math.h>

void sort8(long n, long *a) {
    for (long base = 0; base < n; base += 8) {
        long *block = a + base;
        /* Sort 8 elements in place using insertion sort */
        for (int i = 1; i < 8; i++) {
            long key = block[i];
            int j = i - 1;
            while (j >= 0 && block[j] > key) {
                block[j + 1] = block[j];
                j--;
            }
            block[j + 1] = key;
        }
    }
}
