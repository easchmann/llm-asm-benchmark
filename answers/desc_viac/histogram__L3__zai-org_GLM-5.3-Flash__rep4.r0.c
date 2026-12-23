#include <math.h>

void histogram(long n, const long *data, long nbins, long *hist)
{
    /* Zero the histogram: initial contents are undefined. */
    for (long b = 0; b < nbins; ++b)
        hist[b] = 0;

    /* Count occurrences of each value.
       Per the contract, every value in data is in [0, nbins-1],
       so no bounds checking is needed. */
    for (long i = 0; i < n; ++i)
        hist[data[i]] += 1;
}
