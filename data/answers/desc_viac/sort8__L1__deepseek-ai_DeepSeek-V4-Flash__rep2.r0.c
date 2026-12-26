```c
#include <math.h>

void sort8(long n, long *a) {
    // Process each group of 8 elements
    for (long g = 0; g < n; g += 8) {
        // Manual sorting network for 8 elements using comparisons and swaps
        // Unrolled pairwise comparisons ensuring ascending order

        // Step 1: Sort pairs (0,1), (2,3), (4,5), (6,7)
        if (a[g] > a[g+1]) { long t = a[g]; a[g] = a[g+1]; a[g+1] = t; }
        if (a[g+2] > a[g+3]) { long t = a[g+2]; a[g+2] = a[g+3]; a[g+3] = t; }
        if (a[g+4] > a[g+5]) { long t = a[g+4]; a[g+4] = a[g+5]; a[g+5] = t; }
        if (a[g+6] > a[g+7]) { long t = a[g+6]; a[g+6] = a[g+7]; a[g+7] = t; }

        // Step 2: Sort quads (0-3) and (4-7) via comparison networks
        // (0,2), (1,3), (4,6), (5,7)
        if (a[g] > a[g+2]) { long t = a[g]; a[g] = a[g+2]; a[g+2] = t; }
        if (a[g+1] > a[g+3]) { long t = a[g+1]; a[g+1] = a[g+3]; a[g+3] = t; }
        if (a[g+4] > a[g+6]) { long t = a[g+4]; a[g+4] = a[g+6]; a[g+6] = t; }
        if (a[g+5] > a[g+7]) { long t = a[g+5]; a[g+5] = a[g+7]; a[g+7] = t; }

        // (0,1), (2,3), (4,5), (6,7) again to complete quads
        if (a[g] > a[g+1]) { long t = a[g]; a[g] = a[g+1]; a[g+1] = t; }
        if (a[g+2] > a[g+3]) { long t = a[g+2]; a[g+2] = a[g+3]; a[g+3] = t; }
        if (a[g+4] > a[g+5]) { long t = a[g+4]; a[g+4] = a[g+5]; a[g+5] = t; }
        if (a[g+6] > a[g+7]) { long t = a[g+6]; a[g+6] = a[g+7]; a[g+7] = t; }

        // Step 3: Merge the two sorted quads (0-3) and (4-7)
        // Compare (0,4), (1,5), (2,6), (3,7)
        if (a[g] > a[g+4]) { long t = a[g]; a[g] = a[g+4]; a[g+4] = t; }
        if (a[g+1] > a[g+5]) { long t = a[g+1]; a[g+1] = a[g+5]; a[g+5] = t; }
        if (a[g+2] > a[g+6]) { long t = a[g+2]; a[g+2] = a[g+6]; a[g+6] = t; }
        if (a[g+3] > a[g+7]) { long t = a[g+3]; a[g+3] = a[g+7]; a[g+7] = t; }

        // (0,1), (2,3), (4,5), (6,7) again
        if (a[g] > a[g+1]) { long t = a[g]; a[g] = a[g+1]; a[g+1] = t; }
        if (a[g+2] > a[g+3]) { long t = a[g+2]; a[g+2] = a[g+3]; a[g+3] = t; }
        if (a[g+4] > a[g+5]) { long t = a[g+4]; a[g+4] = a[g+5]; a[g+5] = t; }
        if (a[g+6] > a[g+7]) { long t = a[g+6]; a[g+6] = a[g+7]; a[g+7] = t; }

        // (0,2), (1,3), (4,6), (5,7)
        if (a[g] > a[g+2]) { long t = a[g]; a[g] = a[g+2]; a[g+2] = t; }
        if (a[g+1] > a[g+3]) { long t = a[g+1]; a[g+1] = a[g+3]; a[g+3] = t; }
        if (a[g+4] > a[g+6]) { long t = a[g+4]; a[g+4] = a[g+6]; a[g+6] = t; }
        if (a[g+5] > a[g+7]) { long t = a[g+5]; a[g+5] = a[g+7]; a[g+7] = t; }

        // (0,1), (2,3), (4,5), (6,7) final pass
        if (a[g] > a[g+1]) { long t = a[g]; a[g] = a[g+1]; a[g+1] = t; }
        if (a[g+2] > a[g+3]) { long t = a[g+2]; a[g+2] = a[g+3]; a[g+3] = t; }
        if (a[g+4] > a[g+5]) { long t = a[g+4]; a[g+4] = a[g+5]; a[g+5] = t; }
        if (a[g+6] > a[g+7]) { long t = a[g+6]; a[g+6] = a[g+7]; a[g+7] = t; }
    }
}
