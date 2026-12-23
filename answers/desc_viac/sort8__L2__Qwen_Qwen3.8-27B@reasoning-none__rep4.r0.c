#include <math.h>

void sort8(long n, long *a) {
    for (long i = 0; i < n; i += 8) {
        long *block = a + i;
        // Perform sorting network for 8 elements
        // Step 1: Compare-exchange pairs (0,1), (2,3), (4,5), (6,7)
        if (block[0] > block[1]) { long t = block[0]; block[0] = block[1]; block[1] = t; }
        if (block[2] > block[3]) { long t = block[2]; block[2] = block[3]; block[3] = t; }
        if (block[4] > block[5]) { long t = block[4]; block[4] = block[5]; block[5] = t; }
        if (block[6] > block[7]) { long t = block[6]; block[6] = block[7]; block[7] = t; }

        // Step 2: Compare-exchange pairs (0,2), (1,3), (4,6), (5,7)
        if (block[0] > block[2]) { long t = block[0]; block[0] = block[2]; block[2] = t; }
        if (block[1] > block[3]) { long t = block[1]; block[1] = block[3]; block[3] = t; }
        if (block[4] > block[6]) { long t = block[4]; block[4] = block[6]; block[6] = t; }
        if (block[5] > block[7]) { long t = block[5]; block[5] = block[7]; block[7] = t; }

        // Step 3: Compare-exchange pairs (0,4), (2,6), (1,5), (3,7)
        if (block[0] > block[4]) { long t = block[0]; block[0] = block[4]; block[4] = t; }
        if (block[2] > block[6]) { long t = block[2]; block[2] = block[6]; block[6] = t; }
        if (block[1] > block[5]) { long t = block[1]; block[1] = block[5]; block[5] = t; }
        if (block[3] > block[7]) { long t = block[3]; block[3] = block[7]; block[7] = t; }

        // Step 4: Compare-exchange pairs (1,2), (5,6), (0,4) - wait, need to use correct network
        // Actually, let me use a well-known 8-element sorting network.
        // Let me re-derive using the optimal 19-comparator network.
        // 
        // The standard optimal sorting network for 8 elements uses 19 comparators.
        // Let me use a known correct one:
        //
        // Phase 1 (4 comparators): (0,4), (1,5), (2,6), (3,7)
        // Phase 2 (8 comparators): (0,2), (1,3), (4,6), (5,7), then (0,1), (2,3), (4,5), (6,7)
        // Phase 3 (4 comparators): (0,2), (4,6), (1,5), (3,7)
        // Phase 4 (3 comparators): (1,2), (5,6), (2,4)
        //
        // Hmm, let me just use a simpler approach: use insertion sort on the 8-element block.
        // That's simpler and definitely correct.

        // Let me restart and just do a simple sort on the 8 elements.
        // I'll use a simple O(8^2) sorting method on the 8-element subarray.
        
        // Actually, I already started the network. Let me just complete it properly.
        // Let me use a straightforward approach: copy to temp, sort, copy back.
        
        long temp[8];
        for (int j = 0; j < 8; j++) {
            temp[j] = block[j];
        }
        
        // Simple bubble sort or insertion sort on temp
        for (int j = 0; j < 8; j++) {
            for (int k = j + 1; k < 8; k++) {
                if (temp[j] > temp[k]) {
                    long t = temp[j];
                    temp[j] = temp[k];
                    temp[k] = t;
                }
            }
        }
        
        for (int j = 0; j < 8; j++) {
            block[j] = temp[j];
        }
    }
}
