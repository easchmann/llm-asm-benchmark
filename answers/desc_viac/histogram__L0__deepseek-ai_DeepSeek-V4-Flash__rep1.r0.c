#include <math.h>

void histogram(long n, const long *data, long nbins, long *hist) {
    // Initialize histogram bins to zero
    for (long b = 0; b < nbins; b++) {
        hist[b] = 0;
    }
    
    // Count occurrences of each data value
    for (long i = 0; i < n; i++) {
        long bin = data[i];
        // bin is guaranteed to be in [0, nbins-1] per contract
        hist[bin]++;
    }
}
