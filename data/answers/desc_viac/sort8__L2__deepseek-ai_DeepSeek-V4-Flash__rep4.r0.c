```c
#include <stdint.h>

void sort8(long n, long *a) {
    // Process each group of 8 elements
    for (long g = 0; g < n/8; g++) {
        long *base = a + 8*g;
        
        // Sorting network for 8 elements (optimal swaps → 19 comparisons)
        // Using the standard min/max network structure
        #define SWAP(i, j) do { \
            long tmp; \
            if (base[i] > base[j]) { tmp = base[i]; base[i] = base[j]; base[j] = tmp; } \
        } while(0)
        
        // Layer 1
        SWAP(0, 1); SWAP(2, 3); SWAP(4, 5); SWAP(6, 7);
        // Layer 2
        SWAP(0, 3); SWAP(1, 2); SWAP(4, 7); SWAP(5, 6);
        // Layer 3
        SWAP(0, 2); SWAP(1, 3); SWAP(4, 6); SWAP(5, 7);
        // Layer 4
        SWAP(1, 4); SWAP(3, 6);
        // Layer 5
        SWAP(2, 5); SWAP(3, 4);
        // Layer 6
        SWAP(2, 3); SWAP(4, 5);
        
        #undef SWAP
    }
}
