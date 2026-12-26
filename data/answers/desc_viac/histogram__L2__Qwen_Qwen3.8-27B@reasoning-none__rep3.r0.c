#include <stdlib.h>

void histogram(long n, const long *data, long nbins, long *hist)
{
    /* Initialize hist to zero */
    for (long b = 0; b < nbins; b++) {
        hist[b] = 0;
    }

    /* Count occurrences */
    for (long i = 0; i < n; i++) {
        long v = data[i];
        hist[v]++;
    }
}
