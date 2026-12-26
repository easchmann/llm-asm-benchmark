#include <math.h>

void histogram(long n, const long *data, long nbins, long *hist) {
    // Initialize histogram bins to zero
    for (long j = 0; j < nbins; ++j) {
        hist[j] = 0;
    }
    
    // Count occurrences
    for (long i = 0; i < n; ++i) {
        long index = data[i];
        // Since data values are guaranteed to be in [0, nbins-1],
        // we can safely increment without bounds checks.
        ++hist[index];
    }
}
