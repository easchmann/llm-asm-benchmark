```c
#include <math.h>

void histogram(long n, const long *data, long nbins, long *hist) {
    // Initialize all histogram bins to zero
    for (long b = 0; b < nbins; ++b) {
        hist[b] = 0;
    }
    
    // Count occurrences of each value
    for (long i = 0; i < n; ++i) {
        long value = data[i];
        // Since value is guaranteed to be in [0, nbins-1], we can directly index
        hist[value] += 1;
    }
}
