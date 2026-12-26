#include <math.h>

void sort8(long n, long *a) {
    // Process each group of 8 elements
    for (long g = 0; g < n; g += 8) {
        long *base = a + g;
        
        // Sort the 8 elements using a sorting network
        // This is a standard optimal network for 8 inputs
        
        // Step 1: compare and exchange pairs
        #define SWAP(i,j) do { \
            long t; \
            if (base[i] > base[j]) { t = base[i]; base[i] = base[j]; base[j] = t; } \
        } while(0)
        
        // Network structure (optimal 8-input sorting network)
        SWAP(0,1); SWAP(2,3); SWAP(4,5); SWAP(6,7);
        SWAP(0,2); SWAP(1,3); SWAP(4,6); SWAP(5,7);
        SWAP(1,2); SWAP(5,6);
        SWAP(0,4); SWAP(1,5); SWAP(2,6); SWAP(3,7);
        SWAP(2,4); SWAP(3,5);
        SWAP(1,2); SWAP(3,4); SWAP(5,6);
        
        #undef SWAP
    }
}
