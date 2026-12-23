#include <stddef.h>

void histogram(long n, const long *data, long nbins, long *hist)
{
    /* Zero the histogram first, since its initial contents are undefined. */
    for (long b = 0; b < nbins; ++b) {
        hist[b] = 0;
    }

    /* Count occurrences. Every value in data is guaranteed to be
       in the range [0, nbins-1], so no bounds check is needed. */
    for (long i = 0; i < n; ++i) {
        hist[data[i]] += 1;
    }
}
