```c
#include <math.h>

void sort8(long n, long *a) {
    for (long g = 0; g < n; g += 8) {
        long *base = a + g;
        // Sorting network for 8 elements using compare-and-swap
        #define SWAP(i, j) do { if (base[i] > base[j]) { long t = base[i]; base[i] = base[j]; base[j] = t; } } while (0)
        
        // Optimal sorting network for 8 inputs (24 swaps)
        SWAP(0, 1);
        SWAP(2, 3);
        SWAP(4, 5);
        SWAP(6, 7);
        SWAP(0, 2);
        SWAP(1, 3);
        SWAP(4, 6);
        SWAP(5, 7);
        SWAP(0, 4);
        SWAP(1, 5);
        SWAP(2, 6);
        SWAP(3, 7);
        SWAP(1, 2);
        SWAP(5, 6);
        SWAP(3, 5);
        SWAP(0, 1);
        SWAP(2, 3);
        SWAP(4, 5);
        SWAP(6, 7);
        SWAP(1, 2);
        SWAP(3, 4);
        SWAP(5, 6);
        SWAP(2, 3);
        SWAP(4, 5);
        
        #undef SWAP
    }
}
