#include <stddef.h>

void histogram(long n, const long *data, long nbins, long *hist)
{
    /* The output buffer's initial contents are undefined, so zero it. */
    for (long b = 0; b < nbins; ++b) {
        hist[b] = 0;
    }

    /* Count occurrences. Every value in data is guaranteed to be
       in [0, nbins-1], so no bounds checking is needed. */
    for (long i = 0; i < n; ++i) {
        hist[data[i]]++;
    }
}
