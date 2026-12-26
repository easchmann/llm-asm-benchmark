```c
#include <stddef.h>
#include <math.h>

void histogram(long n, const long *data, long nbins, long *hist) {
    // Initialize histogram bins to zero
    for (long b = 0; b < nbins; ++b) {
        hist[b] = 0;
    }
    
    // Count occurrences of each value
    for (long i = 0; i < n; ++i) {
        long value = data[i];
        // Ensure value is within [0, nbins-1] (guaranteed by contract)
        hist[value] += 1;
    }
}
