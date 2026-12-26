#include <stddef.h>

void histogram(long n, const long *data, long nbins, long *hist)
{
    long i;

    /* Zero the histogram: it's output-only, so initial contents are undefined. */
    for (i = 0; i < nbins; i++) {
        hist[i] = 0;
    }

    /* Count occurrences. Every data[i] is guaranteed to be in [0, nbins-1]. */
    for (i = 0; i < n; i++) {
        hist[data[i]] += 1;
    }
}
