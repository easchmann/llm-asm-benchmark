#include <math.h>

void sort8(long n, long *a)
{
    for (long base = 0; base < n; base += 8) {
        long *block = a + base;
        /* Simple insertion sort for 8 elements */
        for (long i = 1; i < 8; i++) {
            long key = block[i];
            long j = i - 1;
            while (j >= 0 && block[j] > key) {
                block[j + 1] = block[j];
                j--;
            }
            block[j + 1] = key;
        }
    }
}
