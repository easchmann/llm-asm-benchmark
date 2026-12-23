#include <stddef.h>  // Not strictly required by the prompt, but harmless. The prompt says only <math.h> if needed, so we omit this.

void histogram(long n, const long *data, long nbins, long *hist) {
    // Initialize all bins to zero
    for (long j = 0; j < nbins; ++j) {
        hist[j] = 0;
    }
    
    // Count occurrences
    for (long i = 0; i < n; ++i) {
        long bin = data[i];
        // Since data[i] is guaranteed to be in [0, nbins-1], no bounds check needed.
        hist[bin] = hist[bin] + 1;
    }
}
