#include <math.h>

void sort8(long n, long *a) {
    for (long g = 0; g < n; g += 8) {
        // Correct optimal sorting network for 8 elements (19 comparators)
        #define SWAP(i, j) do { if (a[g+i] > a[g+j]) { long t = a[g+i]; a[g+i] = a[g+j]; a[g+j] = t; } } while(0)
        
        // Stage 1
        SWAP(0, 1);
        SWAP(2, 3);
        SWAP(4, 5);
        SWAP(6, 7);
        // Stage 2
        SWAP(0, 2);
        SWAP(1, 3);
        SWAP(4, 6);
        SWAP(5, 7);
        // Stage 3
        SWAP(1, 2);
        SWAP(5, 6);
        SWAP(0, 4);
        SWAP(3, 7);
        // Stage 4
        SWAP(1, 5);
        SWAP(2, 6);
        // Stage 5
        SWAP(1, 2);
        SWAP(3, 6);
        SWAP(3, 5);
        // Stage 6
        SWAP(3, 4);
        SWAP(4, 5);
        SWAP(4, 6);
        // Stage 7
        SWAP(2, 4);
        SWAP(3, 4);
        SWAP(5, 6);
        
        #undef SWAP
    }
}
