#include <stddef.h>

void histogram(long n, const long *data, long nbins, long *hist) {
    // Initialize histogram bins to zero
    for (long i = 0; i < nbins; i++) {
        hist[i] = 0;
    }
    
    // Count occurrences
    for (long i = 0; i < n; i++) {
        long value = data[i];
        hist[value] += 1;
    }
}
