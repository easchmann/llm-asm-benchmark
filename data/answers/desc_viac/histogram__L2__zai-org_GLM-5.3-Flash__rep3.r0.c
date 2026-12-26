#include <stddef.h>

void histogram(long n, const long *data, long nbins, long *hist)
{
    long b;

    /* Output buffer starts with undefined contents, so clear it first. */
    for (b = 0; b < nbins; ++b) {
        hist[b] = 0;
    }

    /* Count occurrences. Every data[i] is guaranteed to be in [0, nbins-1],
       so no bounds checking is needed. */
    for (long i = 0; i < n; ++i) {
        ++hist[data[i]];
    }
}
