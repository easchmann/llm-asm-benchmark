#include <math.h>

void histogram(long n, const long *data, long nbins, long *hist)
{
    /* Initialize histogram to zero */
    for (long b = 0; b < nbins; b++) {
        hist[b] = 0;
    }

    /* Count occurrences of each value in data */
    for (long i = 0; i < n; i++) {
        hist[data[i]]++;
    }
}
