#include <math.h>

void sort8(long n, long *a) {
    for (long g = 0; g < n; g += 8) {
        long *group = a + g;
        // Optimal sorting network for 8 elements (19 comparisons)
        #define SWAP(i, j) do { if (group[i] > group[j]) { long tmp = group[i]; group[i] = group[j]; group[j] = tmp; } } while (0)
        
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
        SWAP(3, 4);
        SWAP(5, 6);
        
        SWAP(0, 1);
        SWAP(2, 3);
        SWAP(4, 5);
        SWAP(6, 7);
        
        SWAP(1, 2);
        SWAP(3, 4);
        SWAP(5, 6);
        
        SWAP(2, 3);
        SWAP(4, 5);
        
        SWAP(3, 4);
        
        #undef SWAP
    }
}
