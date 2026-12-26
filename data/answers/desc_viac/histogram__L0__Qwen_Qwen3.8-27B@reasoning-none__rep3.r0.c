#include <string.h>

void histogram(long n, const long *data, long nbins, long *hist) {
    /* Zero out the histogram */
    memset(hist, 0, nbins * sizeof(long));
    
    /* Accumulate counts */
    for (long i = 0; i < n; i++) {
        hist[data[i]]++;
    }
}
