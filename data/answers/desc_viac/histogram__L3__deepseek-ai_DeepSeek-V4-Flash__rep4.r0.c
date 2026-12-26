#include <stddef.h>

void histogram(long n, const long *data, long nbins, long *hist) {
    // Initialize hist to zero
    for (long i = 0; i < nbins; i++) {
        hist[i] = 0;
    }
    
    // Count occurrences
    for (long i = 0; i < n; i++) {
        long value = data[i];
        // value is guaranteed to be in [0, nbins-1]
        hist[value]++;
    }
}
