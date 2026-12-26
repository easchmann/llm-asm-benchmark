#include <math.h>

void histogram(long n, const long *data, long nbins, long *hist)
{
    /* Initialize all bins to zero; initial contents are undefined. */
    for (long b = 0; b < nbins; b++) {
        hist[b] = 0;
    }

    /* All values in data are already in [0, nbins-1], so no bounds
       checking is needed. Just accumulate the counts. */
    for (long i = 0; i < n; i++) {
        hist[data[i]]++;
    }
}
