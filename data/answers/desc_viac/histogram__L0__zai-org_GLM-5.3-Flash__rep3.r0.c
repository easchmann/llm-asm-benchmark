#include <stddef.h>

void histogram(long n, const long *data, long nbins, long *hist)
{
    /* Zero the output histogram first; its initial contents are undefined. */
    for (long b = 0; b < nbins; b++)
        hist[b] = 0;

    /* Tally each element. Every data[i] is guaranteed to be in [0, nbins-1],
       so no bounds check is needed. */
    for (long i = 0; i < n; i++)
        hist[data[i]]++;
}
