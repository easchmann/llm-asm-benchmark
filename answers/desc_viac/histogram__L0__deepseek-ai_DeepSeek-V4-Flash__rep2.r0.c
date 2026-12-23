#include <math.h>

void histogram(long n, const long *data, long nbins, long *hist) {
    // Initialize histogram bins to zero
    for (long b = 0; b < nbins; b++) {
        hist[b] = 0;
    }
    
    // Count occurrences
    for (long i = 0; i < n; i++) {
        long bin = data[i];
        hist[bin] += 1;
    }
}
