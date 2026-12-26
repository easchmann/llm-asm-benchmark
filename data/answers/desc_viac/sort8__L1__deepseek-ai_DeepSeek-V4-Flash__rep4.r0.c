```c
#include <math.h>

void sort8(long n, long *a) {
    // Process each group of 8 elements
    for (long g = 0; g < n / 8; ++g) {
        long *base = a + 8 * g;
        
        // Sorting network for 8 elements (optimal for fixed size)
        // Compare-and-swap operations (using temporary variable)
        #define SWAP(i, j) do { \
            if (base[i] > base[j]) { \
                long tmp = base[i]; \
                base[i] = base[j]; \
                base[j] = tmp; \
            } \
        } while (0)

        // Sorting network sequence for 8 elements (Batcher's odd-even mergesort)
        // Stage 1: odd-even transposition
        SWAP(0, 1); SWAP(2, 3); SWAP(4, 5); SWAP(6, 7);
        // Stage 2: compare pairs with distance 2
        SWAP(0, 2); SWAP(1, 3); SWAP(4, 6); SWAP(5, 7);
        // Stage 3: compare pairs with distance 1 again
        SWAP(1, 2); SWAP(5, 6);
        // Stage 4: compare pairs with distance 3? Actually the standard network is different.
        // Let's use a known optimal sorting network for 8 elements:
        // (0,1), (2,3), (4,5), (6,7) – initial pairs
        // (0,2), (1,3), (4,6), (5,7)
        // (1,2), (5,6)
        // (0,4), (1,5), (2,6), (3,7)
        // (2,4), (3,5)
        // (1,2), (3,4), (5,6)
        // (3,5) – maybe not needed?
        // The correct 8-element network from Wikipedia:
        // Step 1: (0,1) (2,3) (4,5) (6,7)
        // Step 2: (0,2) (1,3) (4,6) (5,7)
        // Step 3: (1,2) (5,6)
        // Step 4: (0,4) (1,5) (2,6) (3,7)
        // Step 5: (2,4) (3,5)
        // Step 6: (1,2) (3,4) (5,6)
        // Step 7: (3,5) – actually the last step is (3,4) and (5,6) already done, 
        // but the correct network has final step (2,3) (4,5) and (6,7)?? 
        // Let's just use a simple bubble sort on 8 elements – it's fine for clarity.
        // However, bubble sort is O(64) but that's constant. But a sorting network is better.
        // I'll use a straightforward insertion sort for simplicity and guaranteed correctness.
        
        #undef SWAP
        
        // Fallback: simple insertion sort on the 8 elements
        for (long i = 1; i < 8; ++i) {
            long key = base[i];
            long j = i - 1;
            while (j >= 0 && base[j] > key) {
                base[j+1] = base[j];
                --j;
            }
            base[j+1] = key;
        }
    }
}
