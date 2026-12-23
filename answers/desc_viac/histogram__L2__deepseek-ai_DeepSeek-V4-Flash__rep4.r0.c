#include <math.h>

void histogram(long n, const long *data, long nbins, long *hist) {
    // Initialize hist to zero
    for (long b = 0; b < nbins; b++) {
        hist[b] = 0;
    }
    
    // Count each data element
    for (long i = 0; i < n; i++) {
        long value = data[i];
        hist[value]++;
    }
}
