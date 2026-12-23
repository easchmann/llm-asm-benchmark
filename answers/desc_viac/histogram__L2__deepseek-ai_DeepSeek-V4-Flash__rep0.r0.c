#include <stddef.h>

void histogram(long n, const long *data, long nbins, long *hist) {
    // Initialize all histogram bins to zero
    for (long b = 0; b < nbins; ++b) {
        hist[b] = 0;
    }
    
    // Count occurrences
    for (long i = 0; i < n; ++i) {
        hist[data[i]]++;
    }
}
